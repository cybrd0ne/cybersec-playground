#!/usr/bin/env bash
#
# test-harness-ci.sh — verification by asset type, the action-pin check, the
# pass stamp, the push gate, the commit trailer and the local review, each in a
# throwaway repository under a temp directory. No network.
# Run: bash tools/tests/test-harness-ci.sh

set -euo pipefail
IFS=$'\n\t'

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd -- "${HERE}/../.." && pwd -P)"
# shellcheck source=tools/harness/testlib.sh
source "${HERE}/../harness/testlib.sh"

T="$(mktemp -d)"
trap 'rm -rf -- "$T"' EXIT
# Nothing from the caller's git setup: no global hooks, signing or templates.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE HARNESS_CI_GATE HARNESS_VERIFY_STRICT HARNESS_VERIFY_SKIP 2>/dev/null || true

OUT="" RC=0
try() { RC=0; OUT="$("$@" 2>&1)" || RC=$?; }
has() { if [[ "$OUT" == *"$2"* ]]; then _pass "$1"; else _fail "$1"; printf '        output: %s\n' "${OUT:0:400}" >&2; fi; }

# new_repo <dir>: a repository with the harness scripts and hooks in place.
new_repo() {
  mkdir -p "$1/tools" "$1/.githooks"
  git -C "$1" init -q -b develop
  git -C "$1" config user.name t
  git -C "$1" config user.email t@example.invalid
  cp -R "${ROOT}/tools/harness" "$1/tools/harness"
  cp "${ROOT}/.githooks/pre-push" "${ROOT}/.githooks/commit-msg" "$1/.githooks/"
  printf 'x\n' > "$1/README.txt"
}

echo "== check-action-pins"
P="${T}/pins"; mkdir -p "${P}/.github/workflows"
sha="0123456789abcdef0123456789abcdef01234567"
printf 'jobs:\n  a:\n    steps:\n      - uses: actions/checkout@%s  # v1\n      - uses: ./local/action\n      - uses: docker://alpine@sha256:abc\n' "$sha" > "${P}/.github/workflows/ok.yml"
try bash "${ROOT}/tools/harness/check-action-pins.sh" "$P"
assert_eq "pinned, local and digest references pass" 0 "$RC"
printf 'jobs:\n  a:\n    steps:\n      - uses: actions/checkout@v4\n' > "${P}/.github/workflows/tag.yml"
try bash "${ROOT}/tools/harness/check-action-pins.sh" "$P"
assert_eq "a tag reference fails" 1 "$RC"
has "the failure names the file and the remedy" "tag.yml:4 uses actions/checkout@v4"
printf 'jobs:\n  a:\n    uses: org/repo/.github/workflows/w.yml@main\n' > "${P}/.github/workflows/tag.yml"
try bash "${ROOT}/tools/harness/check-action-pins.sh" "$P"
assert_eq "a reusable workflow on a branch fails" 1 "$RC"
rm "${P}/.github/workflows/tag.yml"

echo "== verify: types are detected from the files"
R="${T}/v"; new_repo "$R"
vf() { (cd "$R" && bash tools/harness/verify.sh "$@"); }
try vf --list
has "secrets is always on" "secrets"
has "shell detected (the harness scripts)" "shell"
[[ "$OUT" != *python* ]] && _pass "python not detected without .py" || _fail "python detected without .py"
printf 'print("x")\n' > "$R/app.py"
printf '{"scripts": {}}\n' > "$R/package.json"
printf 'resource "x" "y" {}\n' > "$R/main.tf"
printf 'FROM scratch\n' > "$R/Dockerfile"
printf '<!doctype html><title>t</title>\n' > "$R/index.html"
printf 'a: 1\n' > "$R/conf.yaml"
printf '# t\n' > "$R/notes.md"
mkdir -p "$R/svc" && printf 'module x\n' > "$R/svc/go.mod"
try vf --list
for t in python node terraform docker web yaml markdown go json; do has "detects ${t}" "$t"; done
HARNESS_VERIFY_SKIP="python,go" try vf --list
[[ "$OUT" != *python* && "$OUT" != *$'\ngo'* ]] && _pass "HARNESS_VERIFY_SKIP removes types" || _fail "HARNESS_VERIFY_SKIP did not remove types"
try vf --list --only json,shell
assert_eq "--only keeps the named types" "shell json" "$(tr '\n' ' ' <<< "$OUT" | sed 's/ $//')"

echo "== verify: results"
try vf --only json,shell
assert_eq "clean json and shell pass" 0 "$RC"
has "a PASS line per verifier" "PASS  json"
printf '{ not json\n' > "$R/bad.json"
try vf --only json
assert_eq "invalid json fails" 1 "$RC"
has "the failing verifier is named" "FAIL  json"
rm "$R/bad.json"
printf '#!/usr/bin/env bash\nif then\n' > "$R/broken.sh"
try vf --only shell
assert_eq "a shell syntax error fails" 1 "$RC"
rm "$R/broken.sh"
printf '{"a": // comment\n}\n' > "$R/tsconfig.json"
try vf --only json
assert_eq "tsconfig.json (comments allowed) is not parsed as json" 0 "$RC"
rm "$R/tsconfig.json"

echo "== verify: a missing tool is skipped, or fails under --strict"
mkdir -p "${T}/bin"
for tool in bash git jq grep sed sort head cut mktemp rm mv dirname find cat tr env sh; do
  p="$(command -v "$tool")" && ln -sf "$p" "${T}/bin/${tool}"
done
bare() { (cd "$R" && PATH="${T}/bin" bash tools/harness/verify.sh "$@"); }
try bare --only python
assert_eq "missing ruff is a skip" 0 "$RC"
has "the skip is reported" "SKIP  python     ruff check: ruff is not installed"
try bare --only python --strict
assert_eq "--strict turns the skip into a failure" 1 "$RC"

echo "== verify: built-in secret scan"
k1='-----BEGIN OPENSSH PRIVATE'; k2=' KEY-----'
printf '%s%s\nabc\n' "$k1" "$k2" > "$R/leak.txt"
try vf --only secrets
assert_eq "a private key block fails" 1 "$RC"
has "the file is named" "leak.txt"
rm "$R/leak.txt"
printf 'token = "%s%s"\n' 'ghp_' 'abcdefghijklmnopqrstuvwxyz0123456789' > "$R/leak.py"
try vf --only secrets
assert_eq "a token shape fails" 1 "$RC"
rm "$R/leak.py"
try vf --only secrets
assert_eq "the harness itself is clean" 0 "$RC"

echo "== verify: the project's own checks"
mkdir -p "$R/tools" && printf '#!/usr/bin/env bash\nexit 3\n' > "$R/tools/verify.local.sh"
try vf --only project
assert_eq "a failing tools/verify.local.sh fails the run" 1 "$RC"
printf '#!/usr/bin/env bash\nexit 0\n' > "$R/tools/verify.local.sh"
try vf --only project
assert_eq "a passing one passes" 0 "$RC"

echo "== verify: --changed"
git -C "$R" add -A && git -C "$R" commit -q -m "feat: base"
git -C "$R" checkout -q -b feature/x
printf '{"b": 2}\n' > "$R/new.json"
git -C "$R" add -A && git -C "$R" commit -q -m "feat: json"
try vf --changed develop --list
[[ "$OUT" == *json* && "$OUT" != *python* ]] && _pass "--changed selects types from the changed files only" || _fail "--changed selection: $OUT"

echo "== pass stamp"
S="${T}/s"; new_repo "$S"
git -C "$S" add -A && git -C "$S" commit -q -m "feat: first"
st() { bash "$S/tools/harness/ci-stamp.sh" -C "$S" "$@"; }
try st check
assert_eq "an unstamped commit fails the check" 1 "$RC"
try st write
assert_eq "write exits 0" 0 "$RC"
try st check
assert_eq "the stamped tree passes" 0 "$RC"
assert_eq "the working-tree hash equals the commit's tree" "$(git -C "$S" rev-parse 'HEAD^{tree}')" "$(st tree)"
try st trailer
has "trailer names the tree" "Harness-CI-Pass: v=1 tree=$(git -C "$S" rev-parse 'HEAD^{tree}') at="
has "trailer has no review yet" "review=none"
try st check --require-review
assert_eq "--require-review fails without a review" 1 "$RC"
try st review PASS
assert_eq "review recorded" 0 "$RC"
try st check --require-review
assert_eq "--require-review passes after PASS" 0 "$RC"
try st review MAYBE
assert_eq "an unknown verdict is refused" 2 "$RC"
printf 'y\n' >> "$S/README.txt"
assert_eq "an edit changes the working-tree hash" no "$([[ "$(st tree)" == "$(git -C "$S" rev-parse 'HEAD^{tree}')" ]] && echo yes || echo no)"
git -C "$S" add -A && git -C "$S" commit -q -m "fix: edit"
try st check
assert_eq "the edited commit has no stamp" 1 "$RC"
HARNESS_CI_STAMP_MAX_AGE_HOURS=0 try st check HEAD~1
assert_eq "a stale stamp fails" 1 "$RC"

echo "== pre-push gate"
zero="0000000000000000000000000000000000000000"
push() { RC=0; printf '%s\n' "$1" | (cd "$S" && bash .githooks/pre-push origin url) >/dev/null 2>&1 || RC=$?; echo "$RC"; }
head_sha="$(git -C "$S" rev-parse HEAD)"; prev_sha="$(git -C "$S" rev-parse HEAD~1)"
assert_eq "an unverified tip is refused" 1 "$(push "refs/heads/feature/x ${head_sha} refs/heads/feature/x ${zero}")"
assert_eq "a verified tip is allowed" 0 "$(push "refs/heads/feature/x ${prev_sha} refs/heads/feature/x ${zero}")"
assert_eq "HARNESS_CI_GATE=off lifts the stamp check" 0 "$(HARNESS_CI_GATE=off push "refs/heads/feature/x ${head_sha} refs/heads/feature/x ${zero}")"
assert_eq "the bypass does not lift branch protection" 1 "$(HARNESS_CI_GATE=off push "refs/heads/x ${prev_sha} refs/heads/staging ${zero}")"
assert_eq "a release tag is allowed without a stamp" 0 "$(push "refs/tags/v1.2.3 ${head_sha} refs/tags/v1.2.3 ${zero}")"
assert_eq "a release candidate tag is allowed" 0 "$(push "refs/tags/v1.2.3-rc.1 ${head_sha} refs/tags/v1.2.3-rc.1 ${zero}")"
assert_eq "another tag name is refused" 1 "$(push "refs/tags/latest ${head_sha} refs/tags/latest ${zero}")"
assert_eq "a deletion is not checked" 0 "$(push "(delete) ${zero} refs/heads/feature/x ${head_sha}")"

echo "== commit trailer"
git -C "$S" config core.hooksPath .githooks
printf 'z\n' >> "$S/README.txt"
git -C "$S" add -A
git -C "$S" commit -q -m "fix: no stamp" -m "Harness-CI-Pass: v=1 tree=${zero} at=2030-01-01T00:00:00Z review=PASS"
try git -C "$S" log -1 --format=%B
[[ "$OUT" != *Harness-CI-Pass* ]] && _pass "a hand-written trailer is removed" || _fail "a hand-written trailer survived"
printf 'w\n' >> "$S/README.txt"
st write >/dev/null
git -C "$S" add -A && git -C "$S" commit -q -m "fix: stamped"
try git -C "$S" log -1 --format=%B
has "a stamped tree gets its trailer" "Harness-CI-Pass: v=1 tree=$(git -C "$S" rev-parse 'HEAD^{tree}')"
try git -C "$S" commit -q --allow-empty -m "bad subject"
assert_eq "a non-conventional subject is still refused" 1 "$RC"

echo "== local review with a stub reviewer"
V="${T}/r"; new_repo "$V"
mkdir -p "$V/docs/process" && printf '# brief\n' > "$V/docs/process/code-review.md"
git -C "$V" add -A && git -C "$V" commit -q -m "feat: base"
git -C "$V" checkout -q -b feature/z
printf 'change\n' >> "$V/README.txt"
git -C "$V" add -A && git -C "$V" commit -q -m "feat: change"
rv() { (cd "$V" && HARNESS_REVIEW_CMD="$1" bash tools/harness/review-local.sh --base develop); }
printf '#!/usr/bin/env bash\nprintf "No findings.\\nVERDICT: PASS\\n"\n' > "${T}/ok-reviewer"
printf '#!/usr/bin/env bash\nprintf "[High] broken\\nVERDICT: FAIL\\n"\n' > "${T}/fail-reviewer"
printf '#!/usr/bin/env bash\nprintf "looks fine\\n"\n' > "${T}/mute-reviewer"
chmod 755 "${T}"/*-reviewer
bash "$V/tools/harness/ci-stamp.sh" -C "$V" write >/dev/null
try rv "${T}/ok-reviewer"
assert_eq "a passing review exits 0" 0 "$RC"
try bash "$V/tools/harness/ci-stamp.sh" -C "$V" check --require-review
assert_eq "the verdict is recorded on the stamp" 0 "$RC"
try rv "${T}/fail-reviewer"
assert_eq "a failing review exits 1" 1 "$RC"
try rv "${T}/mute-reviewer"
assert_eq "no verdict line exits 2" 2 "$RC"
printf 'dirty\n' >> "$V/README.txt"
try rv "${T}/ok-reviewer"
assert_eq "uncommitted changes are refused (the review is of the committed tree)" 2 "$RC"

test_summary
