#!/usr/bin/env bash
#
# ci-stamp.sh — the pass stamp behind the push gate and the attestation.
#
# A green local run (tools/harness/ci-local.sh) stamps the CONTENT it verified:
# the git tree hash of the whole working tree (tracked and untracked files,
# .gitignore honoured), written under the repository's common git directory.
# The stamp is content-addressed: run the checks, commit everything they saw,
# and the commit's tree equals the stamped tree. Commit only part of it, or
# edit after the run, and the tree no longer has a stamp.
#
#   - .githooks/pre-push refuses a branch push whose tip tree has no fresh stamp
#   - .githooks/commit-msg writes the stamp into the commit as a trailer:
#       Harness-CI-Pass: v=1 tree=<40 hex> at=<UTC> review=<verdict|none>
#   - CI reads that trailer from a commit signed by a listed attestor
#     (tools/harness/verify-attestation.sh)
#
# Usage: tools/harness/ci-stamp.sh [-C <dir>] <command>
#   write                         stamp the working tree (after a green run)
#   review <PASS|PASS-WITH-ACTIONS|FAIL> [<commit-ish>]
#                                 record a review verdict on an existing stamp
#   check [--require-review] [<commit-ish>...]
#                                 exit 0 when every commit's tree has a fresh
#                                 stamp (default HEAD)
#   trailer [<commit-ish>|<tree>] print the trailer line for a stamped tree
#   attest                        amend HEAD (signed) so its message carries the
#                                 trailer; refuses a HEAD already on a remote
#   tree                          print the working-tree hash
#   list                          list stamps
#
# HARNESS_CI_STAMP_MAX_AGE_HOURS (default 24): an older stamp is stale, because
# the base branch has probably moved under the change.

set -euo pipefail
IFS=$'\n\t'

max_age="${HARNESS_CI_STAMP_MAX_AGE_HOURS:-24}"
dir="."
if [[ "${1:-}" == "-C" ]]; then dir="${2:?-C needs a directory}"; shift 2; fi
cmd="${1:-}"
(($#)) && shift

die() { printf 'ci-stamp: %s\n' "$*" >&2; exit 2; }

root="$(git -C "${dir}" rev-parse --show-toplevel 2>/dev/null)" || die "not a git working tree: ${dir}"
common="$(git -C "${root}" rev-parse --git-common-dir)"
case "${common}" in /*) ;; *) common="${root}/${common}" ;; esac
stamps="${common}/harness-ci-pass"
[[ "${max_age}" =~ ^[0-9]+$ ]] || die "HARNESS_CI_STAMP_MAX_AGE_HOURS must be a number"

# The tree a commit of the whole working tree would have: a throwaway copy of
# the index, add -A, write-tree.
worktree_hash() {
  local tmp tree rc=0 index
  tmp="$(mktemp "${TMPDIR:-/tmp}/ci-stamp-index.XXXXXX")"
  index="$(git -C "${root}" rev-parse --git-path index)"
  case "${index}" in /*) ;; *) index="${root}/${index}" ;; esac
  cp -- "${index}" "${tmp}" 2>/dev/null || true
  if GIT_INDEX_FILE="${tmp}" git -C "${root}" add -A -- . >/dev/null 2>&1; then
    tree="$(GIT_INDEX_FILE="${tmp}" git -C "${root}" write-tree)" || rc=$?
  else
    rc=1
  fi
  rm -f -- "${tmp}"
  ((rc == 0)) || return "${rc}"
  printf '%s\n' "${tree}"
}

# GNU stat first: on GNU, `stat -f %m` prints file-system status and fails.
mtime_of() { stat -c %Y -- "$1" 2>/dev/null || stat -f %m -- "$1" 2>/dev/null; }

fresh() {
  local m
  m="$(mtime_of "$1")" || return 1
  (($(date +%s) - m < max_age * 3600))
}

value() { sed -n "s/^$2=//p" "$1" | head -1; }

# tree_of <commit-ish | tree>: the tree hash.
tree_of() {
  git -C "${root}" rev-parse --verify -q "$1^{tree}" 2>/dev/null
}

case "${cmd}" in
  tree)
    worktree_hash
    ;;
  write)
    tree="$(worktree_hash)" || die "cannot hash the working tree"
    mkdir -p -- "${stamps}"
    printf 'v=1\ntree=%s\nat=%s\nreview=none\n' "${tree}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "${stamps}/${tree}"
    # Old stamps are of no use to anyone.
    find "${stamps}" -type f -mtime +7 -exec rm -f -- {} + 2>/dev/null || true
    printf 'ci-stamp: stamped tree %s\n' "${tree:0:12}"
    ;;
  review)
    verdict="${1:-}"
    case "${verdict}" in PASS | PASS-WITH-ACTIONS | FAIL) ;; *) die "review needs PASS, PASS-WITH-ACTIONS or FAIL" ;; esac
    tree="$(tree_of "${2:-HEAD}")" || die "cannot resolve ${2:-HEAD}"
    f="${stamps}/${tree}"
    [[ -f "$f" ]] && fresh "$f" || die "no fresh stamp for tree ${tree:0:12}: run tools/harness/ci-local.sh first"
    at="$(value "$f" at)"
    printf 'v=1\ntree=%s\nat=%s\nreview=%s\n' "${tree}" "${at}" "${verdict}" > "$f"
    printf 'ci-stamp: review %s recorded for tree %s\n' "${verdict}" "${tree:0:12}"
    ;;
  check)
    need_review="false"
    if [[ "${1:-}" == "--require-review" ]]; then need_review="true"; shift; fi
    (($#)) || set -- HEAD
    rc=0
    for c in "$@"; do
      tree="$(tree_of "$c")" || { printf 'ci-stamp: cannot resolve %s\n' "$c" >&2; rc=1; continue; }
      f="${stamps}/${tree}"
      if [[ ! -f "$f" ]]; then
        printf 'ci-stamp: no pass stamp for %s (tree %s): run the checks on exactly this tree, then commit all of it\n' "$c" "${tree:0:12}" >&2
        rc=1
      elif ! fresh "$f"; then
        printf 'ci-stamp: the pass stamp for %s is older than %s h: run the checks again\n' "$c" "${max_age}" >&2
        rc=1
      elif [[ "${need_review}" == "true" ]]; then
        case "$(value "$f" review)" in
          PASS | PASS-WITH-ACTIONS) ;;
          *) printf 'ci-stamp: no passing review for %s (tree %s): run tools/harness/review-local.sh\n' "$c" "${tree:0:12}" >&2; rc=1 ;;
        esac
      fi
    done
    exit "${rc}"
    ;;
  trailer)
    tree="$(tree_of "${1:-HEAD}")" || exit 1
    f="${stamps}/${tree}"
    [[ -f "$f" ]] && fresh "$f" || exit 1
    at="$(value "$f" at)"
    review="$(value "$f" review)"
    [[ "${at}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || exit 1
    case "${review}" in none | PASS | PASS-WITH-ACTIONS | FAIL) ;; *) exit 1 ;; esac
    printf 'Harness-CI-Pass: v=1 tree=%s at=%s review=%s\n' "${tree}" "${at}" "${review}"
    ;;
  attest)
    hp="$(git -C "${root}" config --get core.hooksPath || true)"
    [[ "${hp}" == ".githooks" || "${hp}" == */.githooks ]] \
      || die "core.hooksPath is not .githooks: run make install-hooks first (the commit-msg hook writes the trailer)"
    line="$("${BASH_SOURCE[0]}" -C "${root}" trailer HEAD)" \
      || die "HEAD's tree has no fresh pass stamp: run tools/harness/ci-local.sh, commit all of it, then attest"
    if git -C "${root}" log -1 --format=%B HEAD | grep -Fxq -- "${line}"; then
      printf 'ci-stamp: HEAD is already attested\n'
      exit 0
    fi
    if [[ -n "$(git -C "${root}" branch -r --contains HEAD 2>/dev/null)" ]]; then
      die "HEAD is already on a remote: attest before pushing, or make a new commit"
    fi
    sign=(-S)
    [[ "${HARNESS_ATTEST_NOSIGN:-}" == "1" ]] && sign=()
    # ${sign[@]+...}: an empty array is "unbound" under set -u on bash 3.2.
    git -C "${root}" commit --amend --no-edit ${sign[@]+"${sign[@]}"} >/dev/null \
      || die "the amend failed (is your signing key available?)"
    git -C "${root}" log -1 --format=%B HEAD | grep -Fxq -- "${line}" \
      || die "the commit-msg hook did not write the trailer"
    printf 'ci-stamp: HEAD attested: %s\n' "${line}"
    ;;
  list)
    [[ -d "${stamps}" ]] || exit 0
    for f in "${stamps}"/*; do
      [[ -f "$f" ]] || continue
      printf '%s  %s  review=%s%s\n' "$(basename -- "$f")" "$(value "$f" at)" "$(value "$f" review)" "$(fresh "$f" || printf '  (stale)')"
    done
    ;;
  -h | --help | "")
    sed -n '3,34p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
    ;;
  *) die "unknown command: ${cmd}" ;;
esac
