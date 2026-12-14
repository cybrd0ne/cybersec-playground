#!/usr/bin/env bash
#
# wait-for-ssh.sh — run by Terraform (local-exec in the pfsense module) before
# pfSense is configured over SSH. Fails fast with the reason instead of
# letting the SSH provisioner retry silently until its timeout.
#
#   1. wait until pfSense's console log says "Bootup complete"
#      (aws ec2 get-console-output; up to BOOT_TIMEOUT seconds)
#   2. try SSH as admin with the lab key, at most SSH_ATTEMPTS times, 20
#      seconds apart: pfSense's sshguard blocks an address after a few failed
#      logins, and a tight retry loop is what gets it blocked
#   3. on failure, say which side blocks: this machine's address versus
#      management_cidr, or pfSense's own firewall
#
# Environment (set by the module): INSTANCE_ID, HOST, REGION, KEY_FILE,
# MANAGEMENT_CIDR; optional BOOT_TIMEOUT (default 900), SSH_ATTEMPTS (default 3).
# Copied by bootstrap.sh from templates/aws/pfsense-wait.sh.

set -euo pipefail
IFS=$'\n\t'

: "${INSTANCE_ID:?}" "${HOST:?}" "${REGION:?}" "${KEY_FILE:?}" "${MANAGEMENT_CIDR:?}"
boot_timeout="${BOOT_TIMEOUT:-900}"
ssh_attempts="${SSH_ATTEMPTS:-3}"

say() { printf 'pfsense-wait: %s\n' "$*"; }
fail() { printf 'pfsense-wait: FAILED: %s\n' "$*" >&2; exit 1; }

start=$(date +%s)
elapsed() { echo $(($(date +%s) - start)); }

# --- 1. boot ------------------------------------------------------------------
say "waiting for ${INSTANCE_ID} to finish booting (up to $((boot_timeout / 60)) minutes)"
while :; do
  console="$(aws ec2 get-console-output --region "${REGION}" --instance-id "${INSTANCE_ID}" --latest \
    --query Output --output text 2>/dev/null || true)"
  if grep -q 'Bootup complete' <<< "${console}"; then
    say "booted after $(elapsed)s"
    break
  fi
  [[ "$(elapsed)" -lt "${boot_timeout}" ]] \
    || fail "pfSense did not report 'Bootup complete' within ${boot_timeout}s; read the console: aws ec2 get-console-output --region ${REGION} --instance-id ${INSTANCE_ID} --latest --output text"
  sleep 15
done

# --- 2. SSH -------------------------------------------------------------------
# ssh_ok: one login as admin; SSH's own error goes to $ssh_error.
ssh_error=""
ssh_ok() {
  ssh_error="$(ssh -i "${KEY_FILE}" -o BatchMode=yes -o ConnectTimeout=8 -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    "admin@${HOST}" true </dev/null 2>&1 >/dev/null)"
}
for attempt in $(seq 1 "${ssh_attempts}"); do
  sleep 20
  if ssh_ok; then
    say "SSH to admin@${HOST} works (attempt ${attempt})"
    exit 0
  fi
  say "SSH attempt ${attempt} of ${ssh_attempts} failed: ${ssh_error:-no message}"
done

# --- 3. why not ---------------------------------------------------------------
me="$(curl -fsS --max-time 5 https://checkip.amazonaws.com 2>/dev/null | tr -d '[:space:]' || true)"
if [[ -n "${me}" && "${MANAGEMENT_CIDR}" == */32 && "${MANAGEMENT_CIDR%/32}" != "${me}" ]]; then
  fail "pfSense booted, but this machine's address is ${me} and management_cidr is ${MANAGEMENT_CIDR}: the security group drops SSH. Set management_cidr = \"${me}/32\" in terraform.tfvars and run ./deploy.sh again."
fi
fail "pfSense booted and the security group admits ${MANAGEMENT_CIDR} (this machine: ${me:-unknown}), but SSH to admin@${HOST} failed ${ssh_attempts} times (last: ${ssh_error:-no message}): pfSense blocks it (its sshguard login protection, or its WAN rules). See 'Troubleshooting' in docs/DEPLOYMENT_GUIDE.md (EC2 serial console)."
