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
#   3. user-data          the *.tftpl templates rendered with sample values,
#                         then shellcheck / php -l / the PowerShell parser (each
#                         SKIP when its tool is not installed) and the VPN
#                         profile's required directives
#   4. tests              tools/tests/test-*.sh (the harness, bootstrap/lab-user.sh)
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

# --- 3. user-data templates, rendered and linted -------------------------------
# templatefile() with sample values (no provider, no network), then the
# linter for each language: shellcheck, php -l, the PowerShell parser. A
# missing linter is a SKIP. The values mirror the modules' templatefile calls.
step "user-data templates rendered and linted"
if ! command -v terraform >/dev/null 2>&1; then
  printf 'verify.local: SKIP template rendering: terraform is not installed\n'
else
  render="${tmp}/render"
  mkdir -p -- "${render}"
  cat > "${render}/main.tf" <<EOF
locals { src = "${src}" }
output "juiceshop" { value = templatefile("\${local.src}/juiceshop-setup.sh.tftpl", { image = "bkimminich/juice-shop:latest" }) }
output "pfsense" {
  value = templatefile("\${local.src}/pfsense-config.php.tftpl", {
    lan1_ip = "10.0.2.10", lan1_bits = "24", lan2_ip = "10.0.3.10", lan2_bits = "24",
    management_cidr = "203.0.113.7/32", vpn_port = 1194, vpn_protocol = "UDP", vpn_cidr = "10.8.0.0/24",
    local_networks = "10.0.2.0/24,10.0.3.0/24", dns_domain = "example.test", dns_server1 = "10.0.3.30", dns_server2 = "10.0.2.10",
    ca_crt_b64 = base64encode("ca"), server_crt_b64 = base64encode("crt"), server_key_b64 = base64encode("key"),
    tls_key_b64 = base64encode("tls"), vpn_user_b64 = base64encode("user"), vpn_pass_b64 = base64encode("pass"),
    admin_pass_b64 = base64encode("admin"),
  })
}
output "ovpn" {
  value = templatefile("\${local.src}/openvpn-client.ovpn.tftpl", {
    environment = "lab", remote = "192.0.2.10", port = 1194, proto = "udp4", server_cn = "lab-openvpn-server",
    ca_pem = "-----BEGIN CERTIFICATE-----\nAA==\n-----END CERTIFICATE-----\n",
    tls_auth_key = "-----BEGIN OpenVPN Static key V1-----\n00\n-----END OpenVPN Static key V1-----\n",
    client_cert = "placeholder client certificate\n", client_key = "placeholder client key\n",
    vpn_username = "trainee", vpn_password = "example-password",
  })
}
output "dc" {
  value = templatefile("\${local.src}/windows-dc-setup.ps1.tftpl", {
    domain_name = "example.test", netbios_name = "EXAMPLE", secret_arn = "arn:aws:secretsmanager:eu-west-1:000000000000:secret:x",
    region = "eu-west-1", dns_forwarder = "10.0.0.2", weak_username = "trainee", weak_password = "Password1",
  })
}
output "client" {
  value = templatefile("\${local.src}/windows-client-setup.ps1.tftpl", {
    domain_name = "example.test", domain_controller_ip = "10.0.3.30",
    secret_arn = "arn:aws:secretsmanager:eu-west-1:000000000000:secret:x", region = "eu-west-1",
  })
}
EOF
  if ! terraform -chdir="${render}" apply -auto-approve -input=false -no-color > "${tmp}/render.log" 2>&1; then
    sed 's/^/        /' "${tmp}/render.log" | tail -20 >&2
    fail "a template did not render: every placeholder needs a value, and \$\${ / %%{ escape a literal \${ / %{"
  else
    for name in juiceshop pfsense ovpn dc client; do
      terraform -chdir="${render}" output -raw "${name}" > "${render}/${name}.out"
    done
    printf 'verify.local: PASS templates rendered\n'

    if bash -n "${render}/juiceshop.out" && { ! command -v shellcheck >/dev/null 2>&1 || shellcheck --severity=warning --shell=bash "${render}/juiceshop.out"; }; then
      printf 'verify.local: PASS juiceshop-setup.sh.tftpl (bash -n, shellcheck)\n'
    else
      fail "juiceshop-setup.sh.tftpl: the rendered script does not pass bash -n / shellcheck"
    fi

    if command -v php >/dev/null 2>&1; then
      if php -l "${render}/pfsense.out" >/dev/null; then
        printf 'verify.local: PASS pfsense-config.php.tftpl (php -l)\n'
      else
        php -l "${render}/pfsense.out" >&2 || true
        fail "pfsense-config.php.tftpl: the rendered script is not valid PHP"
      fi
    else
      printf 'verify.local: SKIP pfsense-config.php.tftpl: php is not installed\n'
    fi

    for d in client remote-cert-tls verify-x509-name '<ca>' '<cert>' '<key>' '<tls-auth>' 'key-direction 1' 'auth-user-pass' '<auth-user-pass>' '</auth-user-pass>'; do
      grep -qF -- "${d}" "${render}/ovpn.out" || fail "openvpn-client.ovpn.tftpl: the profile has no '${d}'"
    done
    printf 'verify.local: PASS openvpn-client.ovpn.tftpl (required directives)\n'

    if command -v pwsh >/dev/null 2>&1; then
      # -File passes the path as an argument; -Command would not.
      cat > "${render}/parse.ps1" <<'EOF'
param([string]$Path)
$tokens = $null; $errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
if ($errors) { $errors | ForEach-Object { $_.ToString() }; exit 1 }
EOF
      for name in dc client; do
        sed -e '/^<\/\{0,1\}powershell>$/d' "${render}/${name}.out" > "${render}/${name}.ps1"
        if pwsh -NoProfile -NonInteractive -File "${render}/parse.ps1" "${render}/${name}.ps1"; then
          printf 'verify.local: PASS %s setup script (PowerShell parser)\n' "${name}"
        else
          fail "windows-${name}-setup.ps1.tftpl: the rendered script does not parse"
        fi
      done
    else
      printf 'verify.local: SKIP windows-*-setup.ps1.tftpl: pwsh is not installed\n'
    fi
  fi
fi

# --- 4. tests: the harness, bootstrap/lab-user.sh -----------------------------
step "tests"
for t in "${root}"/tools/tests/test-*.sh; do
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
