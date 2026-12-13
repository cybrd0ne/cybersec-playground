#!/usr/bin/env bash
#
# testlib.sh — PASS/FAIL helpers for the harness test scripts. Sourced, not
# run; it sets no shell options (the sourcing script owns its strict mode).
#
#   _pass "message"                     PASS++
#   _fail "message"                     FAIL++ (stderr)
#   assert_eq "label" "expected" "got"
#   test_summary                        prints the result; returns 1 on any
#                                       failure — call it last

TEST_NAME="${TEST_NAME:-$(basename "${BASH_SOURCE[1]:-${0}}" .sh)}"
PASS=0
FAIL=0

# $((n + 1)), not ((n++)): the latter returns non-zero when n is 0.
_pass() { PASS=$((PASS + 1)); [[ -z "${TEST_VERBOSE:-}" ]] || echo "  [PASS] $*"; }
_fail() { echo "  [FAIL] $*" >&2; FAIL=$((FAIL + 1)); }

# grep_q <grep args>: a grep that always drains its stdin. Under pipefail,
# `producer | grep -q` leaves at the first match, a producer still writing
# dies, and the pipeline reads as "no match". Use `producer | grep_q -q ...`.
grep_q() { local rc=0; grep "$@" || rc=$?; cat > /dev/null; return "${rc}"; }

assert_eq() {
  if [[ "$2" == "$3" ]]; then
    _pass "$1"
  else
    _fail "$1"
    printf "        expected: '%s'\n        actual:   '%s'\n" "$2" "$3" >&2
  fi
}

test_summary() {
  echo "${TEST_NAME}: ${PASS} passed, ${FAIL} failed"
  [[ "${FAIL}" -eq 0 ]]
}
