#!/usr/bin/env bash
#
# destroy.sh — remove the lab so nothing keeps billing. Run from the lab
# project directory; bootstrap/bootstrap.sh copies it here from
# templates/aws/lab-destroy.sh.
#
#   1. terraform destroy of the lab (instances, Elastic IP, VPC, key pair,
#      secrets, IAM role; local VPN profile and SSH key), retried once
#   2. sweep: anything still tagged with the lab's Environment that costs money
#      (instances, Elastic IPs, volumes, network interfaces) and the lab's
#      named key pair and secret, in case the state lost track of them
#   3. terraform destroy of the bootstrap stack (state bucket with every
#      object version, domain admin secret, IAM role, SSM parameters)
#   4. a report of whatever AWS still lists with the lab's or the bootstrap
#      stack's tags
#
# The bootstrap stack is kept when the lab destroy failed: its bucket holds
# the state needed to finish the job.
#
# Usage: ./destroy.sh [--keep-bootstrap] [--yes] [--dry-run]
#   --keep-bootstrap  leave the bootstrap stack (state bucket, domain secret)
#   --yes             do not ask for confirmation
#   --dry-run         show what would be destroyed or swept; change nothing
#
# Needs: terraform, aws CLI with credentials for the lab's account.

set -euo pipefail
IFS=$'\n\t'

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

keep_bootstrap="false" yes="false" dry="false"
while (($#)); do
  case "$1" in
    --keep-bootstrap) keep_bootstrap="true"; shift ;;
    --yes) yes="true"; shift ;;
    --dry-run) dry="true"; shift ;;
    -h | --help) sed -n '3,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'destroy: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

say() { printf 'destroy: %s\n' "$*"; }
die() { printf 'destroy: %s\n' "$*" >&2; exit 1; }
for tool in terraform aws; do
  command -v "${tool}" >/dev/null 2>&1 || die "${tool} is required"
done
[[ -f terraform.tfvars ]] || die "terraform.tfvars is missing: run this from the lab project directory"

# tfvar <name> <default>: a string value from terraform.tfvars.
tfvar() {
  local v
  v="$(sed -n -E "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"([^\"]*)\".*/\\1/p" terraform.tfvars | head -1)"
  printf '%s' "${v:-$2}"
}
region="$(tfvar aws_region eu-west-1)"
env_name="$(tfvar environment cybersec-lab)"
[[ "${env_name}" =~ ^[a-z][a-z0-9-]{1,30}$ ]] || die "unexpected environment name in terraform.tfvars: ${env_name}"
export AWS_REGION="${region}" AWS_DEFAULT_REGION="${region}"

aws sts get-caller-identity --query Account --output text >/dev/null \
  || die "the AWS CLI has no working credentials for ${region}"

say "lab environment: ${env_name}, region: ${region}"
if [[ "${dry}" != "true" && "${yes}" != "true" ]]; then
  printf 'This permanently deletes the lab%s.\n' "$([[ "${keep_bootstrap}" == "true" ]] || printf ' and its bootstrap stack (state bucket, domain secret)')"
  read -r -p "Type the environment name (${env_name}) to confirm: " answer
  [[ "${answer}" == "${env_name}" ]] || { say "nothing deleted"; exit 0; }
fi

# --- 1. the lab --------------------------------------------------------------
lab_destroyed="true"
terraform init -input=false >/dev/null
if [[ "${dry}" == "true" ]]; then
  terraform plan -destroy -input=false
else
  if ! terraform destroy -auto-approve -input=false; then
    say "destroy failed once (AWS is often still detaching something); retrying in 30 seconds"
    sleep 30
    if ! terraform destroy -auto-approve -input=false; then
      lab_destroyed="false"
      say "terraform destroy failed again; the sweep below removes what it can"
    fi
  fi
fi

# --- 2. sweep what the state lost track of -----------------------------------
# act <description> <command...>: run it, or only print it in a dry run.
act() {
  local what="$1"
  shift
  if [[ "${dry}" == "true" ]]; then say "would ${what}"; return 0; fi
  say "${what}"
  "$@" >/dev/null || say "failed to ${what}"
}
tag_filter=(--filters "Name=tag:Environment,Values=${env_name}" "Name=tag:Project,Values=CybersecurityLab")

instances="$(aws ec2 describe-instances "${tag_filter[@]}" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId' --output text)"
if [[ -n "${instances}" ]]; then
  # shellcheck disable=SC2086  # a whitespace-separated list of instance IDs
  act "terminate instances ${instances//$'\t'/ }" aws ec2 terminate-instances --instance-ids ${instances}
  # shellcheck disable=SC2086
  [[ "${dry}" == "true" ]] || aws ec2 wait instance-terminated --instance-ids ${instances} || true
fi

while IFS=$'\t' read -r alloc assoc; do
  [[ -n "${alloc}" && "${alloc}" != "None" ]] || continue
  [[ -z "${assoc}" || "${assoc}" == "None" ]] || act "disassociate Elastic IP ${alloc}" aws ec2 disassociate-address --association-id "${assoc}"
  act "release Elastic IP ${alloc}" aws ec2 release-address --allocation-id "${alloc}"
done < <(aws ec2 describe-addresses "${tag_filter[@]}" --query 'Addresses[].[AllocationId,AssociationId]' --output text)

for vol in $(aws ec2 describe-volumes "${tag_filter[@]}" "Name=status,Values=available" --query 'Volumes[].VolumeId' --output text | tr '\t' '\n'); do
  act "delete volume ${vol}" aws ec2 delete-volume --volume-id "${vol}"
done

for eni in $(aws ec2 describe-network-interfaces "${tag_filter[@]}" "Name=status,Values=available" --query 'NetworkInterfaces[].NetworkInterfaceId' --output text | tr '\t' '\n'); do
  act "delete network interface ${eni}" aws ec2 delete-network-interface --network-interface-id "${eni}"
done

if aws ec2 describe-key-pairs --key-names "${env_name}-key" >/dev/null 2>&1; then
  act "delete key pair ${env_name}-key" aws ec2 delete-key-pair --key-name "${env_name}-key"
fi
if aws secretsmanager describe-secret --secret-id "${env_name}-lab-credentials" >/dev/null 2>&1; then
  act "delete secret ${env_name}-lab-credentials" aws secretsmanager delete-secret --secret-id "${env_name}-lab-credentials" --force-delete-without-recovery
fi

# --- 3. the bootstrap stack ----------------------------------------------------
if [[ "${keep_bootstrap}" == "true" ]]; then
  say "keeping the bootstrap stack (state bucket, domain secret): about USD 0.40 a month"
elif [[ "${lab_destroyed}" != "true" ]]; then
  say "keeping the bootstrap stack: the lab's state in its bucket still lists resources. Fix the error above and run ./destroy.sh again."
elif [[ -d bootstrap ]]; then
  if [[ "${dry}" == "true" ]]; then
    terraform -chdir=bootstrap plan -destroy -input=false
  else
    terraform -chdir=bootstrap init -input=false >/dev/null
    terraform -chdir=bootstrap destroy -auto-approve -input=false
  fi
else
  say "no bootstrap/ directory here: skipping the bootstrap stack"
fi

# --- 4. report -------------------------------------------------------------------
left="$(
  {
    aws resourcegroupstaggingapi get-resources --tag-filters "Key=Environment,Values=${env_name}" \
      --query 'ResourceTagMappingList[].ResourceARN' --output text
    [[ "${keep_bootstrap}" == "true" ]] || aws resourcegroupstaggingapi get-resources \
      --tag-filters "Key=Project,Values=${env_name}" "Key=Environment,Values=bootstrap" \
      --query 'ResourceTagMappingList[].ResourceARN' --output text
  } | tr '\t' '\n' | grep -v -e ':instance/' -e '^$' || true
)"
if [[ -n "${left}" ]]; then
  say "AWS still lists these tagged resources (the tagging index lags by a few minutes; re-run to check):"
  while IFS= read -r arn; do printf '  %s\n' "${arn}"; done <<< "${left}"
else
  say "no resources of ${env_name} or its bootstrap stack are left in ${region}"
fi
