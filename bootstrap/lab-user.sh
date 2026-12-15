#!/usr/bin/env bash
#
# lab-user.sh — a temporary IAM user that can build and remove one lab and
# nothing else, created and deleted with an administrator profile.
#
#   create   IAM policy "<user>" from bootstrap/lab-deployer-policy.json (EC2 and
#            VPC in the region; IAM roles, instance profiles, the state bucket,
#            secrets and SSM parameters named after the project; everything
#            denied after the expiry), the user, an access key written straight
#            into the AWS CLI profile (the secret is never printed), then a test
#            call with that profile. Safe to run again: an existing user or
#            policy is updated, an existing working key is kept.
#   delete   access keys, policy and user, and the profile from ~/.aws
#   status   what exists, when the permissions expire, whether the profile works
#   render   print the policy for an account ID, without calling AWS
#
# Usage: bootstrap/lab-user.sh <create|delete|status|render> [options]
#   --admin-profile <p>  profile with IAM rights (default: $AWS_PROFILE or default)
#   --profile <p>        profile the lab user's key goes into (default: lab)
#   --project <name>     the lab project name, as CYBERSEC_PLAYGROUND_PROJECT
#                        (default: $CYBERSEC_PLAYGROUND_PROJECT or aws-cybersec-lab)
#   --region <r>         default: $CYBERSEC_PLAYGROUND_AWS_REGION or eu-west-1
#   --days <n>           permissions expire after n days (default: 7)
#   --user <name>        IAM user name (default: lab-deployer)
#   --account <id>       account ID for render (default: asked from AWS)
#   --rotate             create: replace the user's access keys
#   --dry-run            create, delete: print what would change; change nothing
#
# Order: create, bootstrap.sh, deploy.sh ... destroy.sh, delete. After the
# expiry the user can do nothing: run destroy.sh with the admin profile then.

set -euo pipefail
IFS=$'\n\t'

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
policy_template="${here}/lab-deployer-policy.json"

die() { printf 'lab-user: %s\n' "$*" >&2; exit 1; }
say() { printf 'lab-user: %s\n' "$*"; }
did() { if [[ "${dry}" == "true" ]]; then printf 'would be %s' "$1"; else printf '%s' "$1"; fi; }
usage() { sed -n '3,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

cmd="${1:-}"
(($#)) && shift
case "${cmd}" in
  create | delete | status | render) ;;
  -h | --help | "") usage; exit 0 ;;
  *) printf 'lab-user: unknown command: %s\n' "${cmd}" >&2; exit 2 ;;
esac

admin="${AWS_PROFILE:-default}" profile="lab" user="lab-deployer" days="7"
project="${CYBERSEC_PLAYGROUND_PROJECT:-aws-cybersec-lab}"
region="${CYBERSEC_PLAYGROUND_AWS_REGION:-eu-west-1}"
account="" rotate="false" dry="false"
while (($#)); do
  case "$1" in
    --admin-profile) admin="${2:?--admin-profile needs a value}"; shift 2 ;;
    --profile) profile="${2:?--profile needs a value}"; shift 2 ;;
    --project) project="${2:?--project needs a value}"; shift 2 ;;
    --region) region="${2:?--region needs a value}"; shift 2 ;;
    --days) days="${2:?--days needs a value}"; shift 2 ;;
    --user) user="${2:?--user needs a value}"; shift 2 ;;
    --account) account="${2:?--account needs a value}"; shift 2 ;;
    --rotate) rotate="true"; shift ;;
    --dry-run) dry="true"; shift ;;
    *) printf 'lab-user: unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
done

[[ "${project}" =~ ^[a-z][a-z0-9-]{1,30}$ ]] || die "--project must be 2-31 lower-case letters, digits or hyphens: ${project}"
[[ "${region}" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die "not a region: ${region}"
[[ "${days}" =~ ^[1-9][0-9]{0,2}$ ]] || die "--days must be 1-999: ${days}"
[[ "${user}" =~ ^[A-Za-z0-9+=,.@_-]{1,64}$ ]] || die "not an IAM user name: ${user}"
[[ "${profile}" =~ ^[A-Za-z0-9_.-]+$ ]] || die "not a profile name: ${profile}"
[[ "${profile}" != "${admin}" ]] || die "--profile and --admin-profile must differ"
[[ -f "${policy_template}" ]] || die "missing ${policy_template}"
command -v jq >/dev/null 2>&1 || die "jq is required"

# expiry_utc: now + days, ISO 8601 UTC (BSD and GNU date).
expiry_utc() {
  date -u -v+"${days}"d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "+${days} days" +%Y-%m-%dT%H:%M:%SZ
}

# render_policy <account> <expiry>: the policy with every placeholder filled.
render_policy() {
  local out
  out="$(sed -e "s/ACCOUNT/$1/g" -e "s/REGION/${region}/g" -e "s/PROJECT/${project}/g" -e "s/EXPIRY/$2/g" "${policy_template}" | jq -c .)" \
    || die "the rendered policy is not valid JSON"
  grep -qE 'ACCOUNT|REGION|PROJECT|EXPIRY' <<< "${out}" && die "a placeholder is left in the policy"
  printf '%s\n' "${out}"
}

if [[ "${cmd}" == "render" ]]; then
  [[ -n "${account}" ]] || die "render needs --account <12-digit id> (it does not call AWS)"
  [[ "${account}" =~ ^[0-9]{12}$ ]] || die "not an account ID: ${account}"
  render_policy "${account}" "$(expiry_utc)" | jq .
  exit 0
fi

command -v aws >/dev/null 2>&1 || die "the AWS CLI is required"
adm() { aws --profile "${admin}" --region "${region}" "$@"; }
run() {
  local IFS=' '
  if [[ "${dry}" == "true" ]]; then say "would run: aws $*"; return 0; fi
  adm "$@" >/dev/null
}

account="$(adm sts get-caller-identity --query Account --output text 2>/dev/null)" \
  || die "profile ${admin} has no working credentials (log in, or pass --admin-profile)"
policy_arn="arn:aws:iam::${account}:policy/${user}"
user_exists() { adm iam get-user --user-name "${user}" >/dev/null 2>&1; }
policy_exists() { adm iam get-policy --policy-arn "${policy_arn}" >/dev/null 2>&1; }
key_ids() { adm iam list-access-keys --user-name "${user}" --query 'AccessKeyMetadata[].AccessKeyId' --output text | tr '\t' '\n' | grep -v '^$' || true; }
profile_key() { aws configure get aws_access_key_id --profile "${profile}" 2>/dev/null || true; }

# remove_profile_section <file> <section header>: drop that section from an INI file.
remove_profile_section() {
  local file="$1" header="$2" tmp
  [[ -f "${file}" ]] || return 0
  grep -qxF -- "${header}" "${file}" || return 0
  tmp="$(mktemp "${file}.XXXXXX")"
  awk -v h="${header}" '
    /^\[.*\][[:space:]]*$/ { skip = ($0 == h) }
    !skip { print }' "${file}" > "${tmp}"
  chmod 600 "${tmp}"
  mv -- "${tmp}" "${file}"
}

case "${cmd}" in
  status)
    say "account ${account}, admin profile ${admin}, region ${region}"
    if user_exists; then say "user ${user}: exists"; else say "user ${user}: absent"; fi
    if policy_exists; then
      version="$(adm iam get-policy --policy-arn "${policy_arn}" --query Policy.DefaultVersionId --output text)"
      exp="$(adm iam get-policy-version --policy-arn "${policy_arn}" --version-id "${version}" \
        --query 'PolicyVersion.Document' --output json | jq -r '.Statement[] | select(.Sid == "NothingAfterTheExpiry") | .Condition.DateGreaterThan."aws:CurrentTime"')"
      say "policy ${user}: exists, permissions end ${exp}"
    else
      say "policy ${user}: absent"
    fi
    if user_exists; then
      for k in $(key_ids); do say "access key ${k}"; done
    fi
    if [[ -n "$(profile_key)" ]]; then
      if arn="$(aws sts get-caller-identity --profile "${profile}" --query Arn --output text 2>/dev/null)"; then
        say "profile ${profile}: works as ${arn}"
      else
        say "profile ${profile}: configured, but its credentials do not work"
      fi
    else
      say "profile ${profile}: not configured"
    fi
    ;;

  create)
    expiry="$(expiry_utc)"
    doc="$(render_policy "${account}" "${expiry}")"
    say "account ${account}: user ${user} for project ${project} in ${region}, permissions until ${expiry}"

    if policy_exists; then
      # A managed policy keeps at most five versions: drop the oldest spare one.
      # shellcheck disable=SC2016  # backticks are a JMESPath literal
      versions="$(adm iam list-policy-versions --policy-arn "${policy_arn}" \
        --query 'Versions[?IsDefaultVersion==`false`].VersionId' --output text | tr '\t' '\n' | grep -v '^$' || true)"
      if [[ "$(grep -c . <<< "${versions}" || true)" -ge 4 ]]; then
        run iam delete-policy-version --policy-arn "${policy_arn}" --version-id "$(tail -1 <<< "${versions}")"
      fi
      run iam create-policy-version --policy-arn "${policy_arn}" --policy-document "${doc}" --set-as-default
      say "policy ${user}: $(did updated)"
    else
      run iam create-policy --policy-name "${user}" --policy-document "${doc}" \
        --description "Builds and removes the ${project} lab; denies everything after ${expiry}"
      say "policy ${user}: $(did created)"
    fi

    if user_exists; then
      say "user ${user}: exists"
    else
      run iam create-user --user-name "${user}" --tags "Key=Purpose,Value=cybersec-lab" "Key=Project,Value=${project}"
      say "user ${user}: $(did created)"
    fi
    run iam attach-user-policy --user-name "${user}" --policy-arn "${policy_arn}"

    # Remove a policy written inline earlier (an inline policy is limited to 2048 characters).
    if user_exists && adm iam get-user-policy --user-name "${user}" --policy-name "${user}" >/dev/null 2>&1; then
      run iam delete-user-policy --user-name "${user}" --policy-name "${user}"
    fi

    current="$(profile_key)"
    keys="$(if user_exists; then key_ids; fi)"
    if [[ "${rotate}" != "true" && -n "${current}" ]] && grep -qxF -- "${current}" <<< "${keys}"; then
      say "profile ${profile}: already holds key ${current} of ${user}; keeping it (--rotate to replace)"
    else
      for k in ${keys}; do
        run iam delete-access-key --user-name "${user}" --access-key-id "${k}"
        say "access key ${k}: $(did deleted)"
      done
      if [[ "${dry}" == "true" ]]; then
        say "would create an access key and write it into profile ${profile}"
      else
        creds="$(adm iam create-access-key --user-name "${user}" --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)"
        IFS=$'\t' read -r key_id secret <<< "${creds}"
        unset creds
        aws configure set aws_access_key_id "${key_id}" --profile "${profile}"
        aws configure set aws_secret_access_key "${secret}" --profile "${profile}"
        unset secret
        aws configure set aws_session_token "" --profile "${profile}"
        aws configure set region "${region}" --profile "${profile}"
        say "access key ${key_id}: written into profile ${profile} (the secret was not printed)"
      fi
    fi

    if [[ "${dry}" != "true" ]]; then
      # New IAM keys take a few seconds to be accepted everywhere.
      for i in $(seq 1 12); do
        if arn="$(aws sts get-caller-identity --profile "${profile}" --query Arn --output text 2>/dev/null)"; then
          say "profile ${profile} works as ${arn}"
          break
        fi
        [[ "${i}" -lt 12 ]] || die "profile ${profile} does not work yet; try: bootstrap/lab-user.sh status --admin-profile ${admin}"
        sleep 5
      done
      printf '\nNext:\n  export AWS_PROFILE=%s\n  CYBERSEC_PLAYGROUND_PROJECT=%s CYBERSEC_PLAYGROUND_AWS_REGION=%s bash bootstrap/bootstrap.sh\n  cd projects/%s && ./deploy.sh\nWhen done: ./destroy.sh, then bootstrap/lab-user.sh delete --admin-profile %s\n' \
        "${profile}" "${project}" "${region}" "${project}" "${admin}"
    fi
    ;;

  delete)
    if user_exists; then
      for k in $(key_ids); do
        run iam delete-access-key --user-name "${user}" --access-key-id "${k}"
        say "access key ${k}: $(did deleted)"
      done
      if adm iam get-user-policy --user-name "${user}" --policy-name "${user}" >/dev/null 2>&1; then
        run iam delete-user-policy --user-name "${user}" --policy-name "${user}"
      fi
      for arn in $(adm iam list-attached-user-policies --user-name "${user}" --query 'AttachedPolicies[].PolicyArn' --output text | tr '\t' '\n'); do
        run iam detach-user-policy --user-name "${user}" --policy-arn "${arn}"
      done
      run iam delete-user --user-name "${user}"
      say "user ${user}: $(did deleted)"
    else
      say "user ${user}: absent"
    fi
    if policy_exists; then
      # shellcheck disable=SC2016  # backticks are a JMESPath literal
      for v in $(adm iam list-policy-versions --policy-arn "${policy_arn}" \
        --query 'Versions[?IsDefaultVersion==`false`].VersionId' --output text | tr '\t' '\n'); do
        run iam delete-policy-version --policy-arn "${policy_arn}" --version-id "${v}"
      done
      run iam delete-policy --policy-arn "${policy_arn}"
      say "policy ${user}: $(did deleted)"
    fi
    if [[ "${dry}" == "true" ]]; then
      say "would remove profile ${profile} from the AWS CLI files"
    else
      remove_profile_section "${AWS_SHARED_CREDENTIALS_FILE:-${HOME}/.aws/credentials}" "[${profile}]"
      remove_profile_section "${AWS_CONFIG_FILE:-${HOME}/.aws/config}" "[profile ${profile}]"
      say "profile ${profile}: removed"
    fi
    ;;
esac
