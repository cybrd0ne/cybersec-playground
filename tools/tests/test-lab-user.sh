#!/usr/bin/env bash
#
# test-lab-user.sh — bootstrap/lab-user.sh without AWS: the policy it renders
# and the input it refuses. No network.
# Run: bash tools/tests/test-lab-user.sh

set -euo pipefail
IFS=$'\n\t'

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd -- "${HERE}/../.." && pwd -P)"
# shellcheck source=tools/harness/testlib.sh
source "${ROOT}/tools/harness/testlib.sh"

S="${ROOT}/bootstrap/lab-user.sh"
OUT="" RC=0
try() { RC=0; OUT="$("$@" 2>&1)" || RC=$?; }

echo "== render"
try bash "$S" render --account 123456789012 --project my-lab --region eu-west-1 --days 3
assert_eq "render exits 0" 0 "$RC"
doc="${OUT}"
assert_eq "valid JSON" ok "$(jq -e . >/dev/null 2>&1 <<< "${doc}" && echo ok || echo bad)"
assert_eq "no placeholder left" 0 "$(grep -cE 'ACCOUNT|REGION|PROJECT|EXPIRY' <<< "${doc}" || true)"
assert_eq "region condition" eu-west-1 "$(jq -r '.Statement[] | select(.Sid=="Ec2AndVpcInTheLabRegion") | .Condition.StringEquals."aws:RequestedRegion"' <<< "${doc}")"
assert_eq "roles scoped to the project" "arn:aws:iam::123456789012:role/my-lab-*" "$(jq -r '.Statement[] | select(.Sid=="LabRoles") | .Resource' <<< "${doc}")"
assert_eq "PassRole only to EC2" ec2.amazonaws.com "$(jq -r '.Statement[] | select(.Sid=="PassLabRolesToEc2Only") | .Condition.StringEquals."iam:PassedToService"' <<< "${doc}")"
assert_eq "secrets scoped to the project" 2 "$(jq '[.Statement[] | select(.Sid=="LabSecrets") | .Resource[] | select(contains(":secret:my-lab"))] | length' <<< "${doc}")"
exp="$(jq -r '.Statement[] | select(.Sid=="NothingAfterTheExpiry") | .Condition.DateGreaterThan."aws:CurrentTime"' <<< "${doc}")"
assert_eq "expiry is an ISO date" ok "$([[ "${exp}" =~ ^20[0-9]{2}-[01][0-9]-[0-3][0-9]T[0-9:]{8}Z$ ]] && echo ok || echo "bad: ${exp}")"
assert_eq "the expiry is a Deny of everything" "Deny *" "$(jq -r '.Statement[] | select(.Sid=="NothingAfterTheExpiry") | "\(.Effect) \(.Action)"' <<< "${doc}")"
size="$(jq -c . <<< "${doc}" | tr -d '[:space:]' | wc -c | tr -d ' ')"
assert_eq "fits a managed policy (6144 characters)" ok "$([[ "${size}" -le 6144 ]] && echo ok || echo "bad: ${size}")"

echo "== refused input"
try bash "$S" render --project my-lab
assert_eq "render needs an account" 1 "$RC"
try bash "$S" render --account 12345 --project my-lab
assert_eq "a short account ID is refused" 1 "$RC"
try bash "$S" render --account 123456789012 --project "My Lab"
assert_eq "a project name with a space is refused" 1 "$RC"
try bash "$S" render --account 123456789012 --project "x/../y"
assert_eq "a project name with a slash is refused" 1 "$RC"
try bash "$S" render --account 123456789012 --region "eu-west-1; rm"
assert_eq "a malformed region is refused" 1 "$RC"
try bash "$S" render --account 123456789012 --days 0
assert_eq "--days 0 is refused" 1 "$RC"
try bash "$S" create --admin-profile lab --profile lab
assert_eq "the admin and lab profiles must differ" 1 "$RC"
try bash "$S" frobnicate
assert_eq "an unknown command is a usage error" 2 "$RC"
try bash "$S" status --bogus
assert_eq "an unknown option is a usage error" 2 "$RC"
try bash "$S" --help
assert_eq "--help exits 0" 0 "$RC"

test_summary
