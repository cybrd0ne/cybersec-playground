# ADR-0002 — pfSense is configured over SSH by Terraform; labs are created and removed by deploy.sh and destroy.sh

- Status: Proposed
- Date: 2026-12-13
- Closes-when: a lab has been deployed, connected to over OpenVPN and destroyed with these templates, and ARCHITECTURE.md describes the mechanism without the "not applied in AWS" known gap

## Context

pfSense was configured by a shell script in user data that pfSense does not
run by itself: a `null_resource` fetched it over SSH, the script installed the
AWS CLI with pip, generated certificates with openssl and edited the
configuration through `pfSsh.php` heredocs. The VPN user was written to a
field pfSense does not authenticate against, the provisioner copied a
hard-coded user's files, and nothing failed when OpenVPN did not come up.
Teardown was `terraform destroy` plus a manual key pair deletion, and the
bootstrap script generated deploy and cleanup scripts from heredocs.

## Options considered

1. **Terraform generates the PKI and passwords; one provisioner uploads a
   PHP script over SSH and runs it with pfSense's PHP; the apply fails unless
   OpenVPN listens** — one mechanism, no tools installed on pfSense, the VPN
   profile is a Terraform file, and a failure stops the apply with its step.
2. **pfSense configuration through user data or a prepared `config.xml`** —
   the Netgate image does not run arbitrary user data, and a full `config.xml`
   would replace the image's own defaults.
3. **A REST API package on pfSense** — a third-party package to install over
   SSH first; more moving parts than option 1.
4. **Do nothing** — the VPN did not work.

## Decision

We configure pfSense with `pfsense-config.php.tftpl`, run once per instance by
`terraform_data.pfsense_config` over SSH from `management_cidr`, and we create
and remove labs with `deploy.sh` and `destroy.sh`, which are templates mapped
into each project like every other file.

## Consequences

- The apply needs SSH from `management_cidr` to pfSense; a changed public
  address means updating `management_cidr` first.
- The PHP depends on pfSense's internal functions and configuration layout;
  a pfSense release that changes them breaks the apply loudly (the script
  checks the functions it calls and that both passwords authenticate).
- Passwords and keys live in the Terraform state (encrypted in the state
  bucket) and in one Secrets Manager secret per lab.
- `destroy.sh` is the one way to remove a lab; it keeps the bootstrap stack
  when the lab destroy fails, so the state survives.

## Evidence

- `templates/aws/pfsense-main.tf` `terraform_data.pfsense_config` — the provisioner and the OpenVPN listening check
- `templates/aws/pfsense-config.php.tftpl` — the configuration it applies
- `templates/aws/lab-destroy.sh` — teardown, sweep and report
- pfSense source `src/etc/inc/auth.inc` `local_user_set_password()` — signature changed to a config accessor (commit 1bb9c4076f), why the script writes `bcrypt-hash` itself
