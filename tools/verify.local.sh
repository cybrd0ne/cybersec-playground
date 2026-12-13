#!/usr/bin/env bash
#
# verify.local.sh — this repository's own checks, run by tools/harness/verify.sh
# as the "project" type, locally and in CI (docs/process/ci-and-gates.md).
#
#   1. bootstrap layout   every file in templates/aws/ is mapped by
#                         bootstrap/bootstrap.sh (or listed in UNMAPPED below),
#                         and every mapped file exists
#   2. terraform validate the templates laid out in a temporary directory the
#                         way bootstrap.sh lays them out, then init -backend=false
#                         and validate in the root and in bootstrap/. Providers
#                         are cached under the git directory. SKIP when
#                         terraform is not installed (FAIL with --strict or
#                         HARNESS_VERIFY_STRICT=1)
#   3. harness tests      tools/tests/test-harness-*.sh
#
# Usage: tools/verify.local.sh
# Needs: bash, git, jq, perl; terraform for check 2 (network on its first run).

set -euo pipefail
IFS=$'\n\t'

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
src="${root}/templates/aws"
# Files in templates/aws that bootstrap.sh deliberately does not copy.
UNMAPPED=("terraform.tfvars.example")

tmp="$(mktemp -d "${TMPDIR:-/tmp}/verify-local.XXXXXX")"
trap 'rm -rf -- "${tmp}"' EXIT
bad=0
fail() { printf 'verify.local: FAIL %s\n' "$*" >&2; bad=1; }
step() { printf '== verify.local: %s\n' "$*"; }

# --- 1. bootstrap layout -------------------------------------------------------
step "bootstrap file mapping"
# Sourcing defines the mapping arrays; main runs only when the file is executed.
# shellcheck source=bootstrap/bootstrap.sh
source "${root}/bootstrap/bootstrap.sh"
((${#FILE_MAPPING_KEYS[@]} == ${#FILE_MAPPING_VALUES[@]})) \
  || fail "bootstrap.sh: FILE_MAPPING_KEYS has ${#FILE_MAPPING_KEYS[@]} entries, FILE_MAPPING_VALUES ${#FILE_MAPPING_VALUES[@]}: they are read pairwise"
for key in "${FILE_MAPPING_KEYS[@]}"; do
  [[ -f "${src}/${key}" ]] || fail "bootstrap.sh maps ${key}, which is not in templates/aws/: fix the name or remove the pair"
done
files="$(git -C "${root}" ls-files -co --exclude-standard -- templates/aws)" \
  || { fail "git ls-files failed: cannot list templates/aws"; files=""; }
[[ -n "${files}" ]] || fail "templates/aws/ lists no files: the mapping check checked nothing"
while IFS= read -r f; do
  [[ -n "${f}" ]] || continue
  name="${f##*/}" mapped="false"
  # ${arr[@]+...}: an empty array is "unbound" under set -u on bash 3.2.
  for key in "${FILE_MAPPING_KEYS[@]}" ${UNMAPPED[@]+"${UNMAPPED[@]}"}; do
    [[ "${key}" == "${name}" ]] && { mapped="true"; break; }
  done
  [[ "${mapped}" == "true" ]] || fail "templates/aws/${name} is not mapped by bootstrap.sh: add it to FILE_MAPPING_KEYS and FILE_MAPPING_VALUES, or to UNMAPPED in tools/verify.local.sh"
done <<< "${files}"

# --- 2. terraform validate of the laid-out project ------------------------------
step "terraform validate (templates laid out as bootstrap.sh does)"
if ! command -v terraform >/dev/null 2>&1; then
  if [[ "${HARNESS_VERIFY_STRICT:-0}" == "1" ]]; then
    fail "terraform is not installed (strict)"
  else
    printf 'verify.local: SKIP terraform validate: terraform is not installed\n'
  fi
else
  lab="${tmp}/lab"
  for i in "${!FILE_MAPPING_KEYS[@]}"; do
    target="${lab}/${FILE_MAPPING_VALUES[i]}"
    mkdir -p -- "$(dirname -- "${target}")"
    cp -- "${src}/${FILE_MAPPING_KEYS[i]}" "${target}"
  done
  common="$(git -C "${root}" rev-parse --git-common-dir)"
  case "${common}" in /*) ;; *) common="${root}/${common}" ;; esac
  export TF_PLUGIN_CACHE_DIR="${common}/harness-terraform-plugins"
  export TF_IN_AUTOMATION=1 TF_INPUT=0 CHECKPOINT_DISABLE=1
  mkdir -p -- "${TF_PLUGIN_CACHE_DIR}"
  for dir in "${lab}" "${lab}/bootstrap"; do
    label="${dir#"${lab}"}"; label="root${label}"
    if ! terraform -chdir="${dir}" init -backend=false -input=false -no-color > "${tmp}/init.log" 2>&1; then
      sed 's/^/        /' "${tmp}/init.log" | tail -20 >&2
      fail "${label}: terraform init failed (providers are downloaded on the first run: is the network up?)"
      continue
    fi
    if terraform -chdir="${dir}" validate -no-color > "${tmp}/validate.log" 2>&1; then
      printf 'verify.local: PASS terraform validate %s\n' "${label}"
    else
      sed "s|${lab}/||g; s/^/        /" "${tmp}/validate.log" >&2
      fail "${label}: terraform validate failed (paths are as bootstrap.sh lays them out; the source is templates/aws/<module>-<file>)"
    fi
  done
fi

# --- 3. harness tests ----------------------------------------------------------
step "harness tests"
for t in "${root}"/tools/tests/test-harness-*.sh; do
  [[ -f "${t}" ]] || continue
  if bash "${t}" > "${tmp}/test.log" 2>&1; then
    printf 'verify.local: PASS %s (%s)\n' "${t#"${root}/"}" "$(tail -1 "${tmp}/test.log")"
  else
    grep -E 'FAIL|^test-' "${tmp}/test.log" | sed 's/^/        /' | head -40 >&2
    fail "${t#"${root}/"}"
  fi
done

[[ "${bad}" -eq 0 ]] || exit 1
printf 'verify.local: all checks passed\n'
