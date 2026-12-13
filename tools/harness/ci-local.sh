#!/usr/bin/env bash
#
# ci-local.sh — the local run that earns a pass stamp: the harness checks, the
# verification for every asset type the repository holds, and then the stamp
# for exactly the content that was verified. CI runs the same two scripts.
#
# Usage: tools/harness/ci-local.sh [--changed <base-ref>] [--strict] [--no-stamp]
#   --changed <ref>  verify only the asset types among files that differ from
#                    the merge base with <ref> (the pass is still for the whole tree)
#   --strict         a missing verifier tool fails the run
#   --no-stamp       do not write the stamp (CI sets this: GITHUB_ACTIONS=true)
#
# After a green run: commit everything, then push. The commit hook records the
# stamp in the commit message.

set -euo pipefail
IFS=$'\n\t'

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
verify_args=() stamp="true"
[[ "${GITHUB_ACTIONS:-}" == "true" ]] && stamp="false"
while (($#)); do
  case "$1" in
    --changed) verify_args+=(--changed "${2:?--changed needs a ref}"); shift 2 ;;
    --strict) verify_args+=(--strict); shift ;;
    --no-stamp) stamp="false"; shift ;;
    -h | --help) sed -n '3,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'ci-local: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

bash "${here}/check.sh"
# ${arr[@]+...}: an empty array is "unbound" under set -u on bash 3.2.
bash "${here}/verify.sh" ${verify_args[@]+"${verify_args[@]}"}

if [[ "${stamp}" == "true" ]]; then
  bash "${here}/ci-stamp.sh" write
  printf 'ci-local: passed. Commit ALL of this tree, then push (a partial commit has no stamp).\n'
else
  printf 'ci-local: passed\n'
fi
