#!/usr/bin/env bash
#
# deploy.sh — create the lab from this project directory: terraform init,
# plan, a confirmation, apply, then how to connect. bootstrap/bootstrap.sh
# copies it here from templates/aws/lab-deploy.sh.
#
# Usage: ./deploy.sh [--yes]
#   --yes   apply the plan without asking
#
# Creates billable AWS resources (pfSense Plus adds a Marketplace hourly fee).
# Remove everything with ./destroy.sh.

set -euo pipefail
IFS=$'\n\t'

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

yes="false"
while (($#)); do
  case "$1" in
    --yes) yes="true"; shift ;;
    -h | --help) sed -n '3,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'deploy: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

for tool in terraform aws; do
  command -v "${tool}" >/dev/null 2>&1 || { printf 'deploy: %s is required\n' "${tool}" >&2; exit 1; }
done
[[ -f terraform.tfvars ]] || { printf 'deploy: terraform.tfvars is missing: run bootstrap/bootstrap.sh first\n' >&2; exit 1; }

plan="lab.tfplan"
trap 'rm -f -- "${plan}"' EXIT

terraform init -input=false
terraform plan -input=false -out="${plan}"

if [[ "${yes}" != "true" ]]; then
  printf '\nThis creates billable AWS resources (instances, an Elastic IP, the pfSense Plus\nMarketplace fee). Remove them with ./destroy.sh when you are done.\n'
  read -r -p "Apply this plan? (yes/no): " answer
  [[ "${answer}" == "yes" ]] || { printf 'deploy: nothing applied\n'; exit 0; }
fi

terraform apply -input=false "${plan}"
printf '\n'
terraform output -raw next_steps
