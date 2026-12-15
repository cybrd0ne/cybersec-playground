# cybersec-playground — architecture

What the system **is now**. Present tense, no history: how it got here is in
git and in `docs/adr/closed/`. Each statement that came from a decision cites
its record, `(ADR-NNNN)`. Keep this file a map of a few screens; detail goes in
`docs/` and the README files it links.

## Purpose

Terraform templates and a bootstrap script that build an isolated AWS lab for
security training: a pfSense firewall in front of an intentionally vulnerable
web application (OWASP Juice Shop) and a small Windows Active Directory
domain, reached over OpenVPN. Each lab a person bootstraps lives as a project
under `projects/`.

## Terms

| Term | Means | Not |
|---|---|---|
| template | a file in `templates/aws/`, the flat source of every lab | a deployed lab |
| lab project | `projects/<name>/`, the laid-out copy `bootstrap.sh` makes and a person deploys | this repository |
| bootstrap stack | `bootstrap-main.tf`, laid out as `projects/<name>/bootstrap/`: state bucket, domain admin secret, execution role, SSM parameters | the `bootstrap/` folder of this repository (the script) |
| user-data template | `*.tftpl`, rendered by `templatefile()` at plan time: boot scripts, the pfSense configuration, the VPN client profile | a script that runs as it stands |

## Components

| Component | Path | Responsibility | Talks to |
|---|---|---|---|
| Bootstrap script | `bootstrap/bootstrap.sh` | Checks prerequisites, lays the templates out as a lab project, applies the bootstrap stack, writes `backend.tf` and `terraform.tfvars` | AWS CLI, Terraform |
| Bootstrap stack | `templates/aws/bootstrap-*.tf` | S3 state bucket (versioned, encrypted, locked), domain admin secret, execution role, SSM parameters | AWS |
| Root module | `templates/aws/main.tf`, `variables.tf`, `outputs.tf` | Providers, AMI lookups, the SSH key pair (RSA), host addresses, wiring of the modules | the modules below |
| network | `templates/aws/network-*.tf` | VPC, one public and two private subnets, route tables (the VPC resolver stays the DNS) | — |
| security | `templates/aws/security-*.tf` | Security groups: pfSense (management from `management_cidr`, OpenVPN from anywhere, the VPC), Juice Shop and Windows (the VPC and the VPN network) | network |
| pfsense | `templates/aws/pfsense-*.tf`, `pfsense-config.php.tftpl`, `openvpn-client.ovpn.tftpl` | Firewall with three interfaces (WAN, LAN, LAN2), Elastic IP, default routes of the private subnets, VPN PKI and passwords, configuration over SSH, the client profile, the lab credentials secret | network, security |
| juiceshop | `templates/aws/juiceshop-*.tf`, `juiceshop-setup.sh.tftpl` | Juice Shop in Docker on Amazon Linux 2023, private subnet 1 | pfsense (egress) |
| windows | `templates/aws/windows-*.tf`, `windows-*-setup.ps1.tftpl` | Domain controller and a domain-joined client, private subnet 2; an instance role that reads only the domain admin secret | pfsense (egress), Secrets Manager |
| Lab scripts | `templates/aws/lab-deploy.sh`, `lab-destroy.sh` | `deploy.sh` and `destroy.sh` in each lab project | Terraform, AWS CLI |
| Lab projects | `projects/` (git submodule) | Bootstrapped labs and lab material, in a separate repository | — |
| Development harness | `AGENTS.md`, `docs/process/`, `tools/harness/`, `.claude/` | How changes are made, checked and reviewed; map: `docs/harness-map.html` | — |

```mermaid
flowchart LR
  person([Person]) -->|OpenVPN from anywhere| pf[pfSense<br/>public subnet, EIP]
  person -->|SSH, HTTPS from management_cidr| pf
  pf -->|LAN| js[Juice Shop<br/>private subnet 1]
  pf -->|LAN2| dc[Domain controller<br/>private subnet 2]
  pf -->|LAN2| cl[Windows client<br/>private subnet 2]
  cl -.domain join.-> dc
  dc -.password at boot.-> sm[(Secrets Manager)]
  cl -.password at boot.-> sm
  tf[Terraform] -.configuration over SSH.-> pf
  boot[bootstrap stack] --> sm
  boot --> s3[(S3 state bucket)]
```

## Main flows

1. **Create a lab.** A person runs `bootstrap/bootstrap.sh` with the
   `CYBERSEC_PLAYGROUND_*` environment variables. It copies each template to
   its place under `projects/<name>/` (the `FILE_MAPPING_*` arrays), applies
   the bootstrap stack and writes `backend.tf` and `terraform.tfvars`.
2. **Deploy.** `./deploy.sh` plans and, after the person agrees, applies. The
   pfsense module waits for pfSense to boot, uploads the rendered
   `pfsense-config.php` over SSH, runs it with pfSense's PHP (interfaces,
   certificates, OpenVPN server, VPN user, admin password, firewall rules) and
   fails the apply unless OpenVPN listens. Terraform writes
   `<environment>-vpn.ovpn` and `<environment>-ssh.pem` next to `main.tf`.
   Juice Shop and the Windows hosts wait for internet access through pfSense;
   the Windows hosts then read the domain admin password from Secrets Manager.
3. **Use the lab.** The person imports the profile into an OpenVPN client and
   connects; the profile carries a client certificate and the VPN user's
   credentials, and the server requires both. The person reaches the private
   subnets. VPN clients get
   the domain controller and pfSense as DNS servers.
4. **Remove the lab.** `./destroy.sh` destroys the lab, sweeps billable
   leftovers tagged with the lab's `Environment`, destroys the bootstrap stack
   and reports what AWS still lists.
5. **Change a template.** Branch, edit `templates/aws/`, `make ci` (which lays
   the templates out the same way, validates them, and renders and lints the
   user-data templates), pull request to `main`.

## Invariants

- Only pfSense has a public address; the private subnets route through its
  LAN interfaces (`docs/process/scoped/lab-templates.md`).
- `management_cidr` is never `0.0.0.0/0` (a validation in `variables.tf`).
- No password is rendered into user data; Windows hosts read the domain admin
  password at boot. The deliberately weak training account is the exception.
- Everything that costs money while the lab exists is in the lab's state or
  tagged with its `Environment`, so `destroy.sh` can remove it; secrets have
  no recovery window.
- Every template is mapped by `bootstrap.sh`, the laid-out project passes
  `terraform validate`, and the user-data templates render and pass their
  linters (`tools/verify.local.sh`).
- Templates are in canonical format (`terraform fmt`, `tools/harness/verify.sh`).
- No state, plan, `.tfvars` or key file is committed (`.gitignore`; the guard
  refuses an agent reading or writing them).
- Decision records close when implemented; their results live in this file,
  the documents it links, or a check (ADR-0001; enforced by
  `tools/harness/adr.sh check`).

## Naming and tags

Lab resources are named `${var.environment}-<role>`, bootstrap stack resources
`${var.project_name}-<role>`; `bootstrap.sh` uses the project name for both.
The AWS provider's `default_tags` in `main.tf` tag every lab resource with
`Environment`, `Project` (`CybersecurityLab`), `Owner` and `ManagedBy`.

## One way to do it

| Job | The mechanism |
|---|---|
| Lay out a lab project from the templates | `bootstrap/bootstrap.sh` (`FILE_MAPPING_KEYS`, `FILE_MAPPING_VALUES`) |
| Configure pfSense | `pfsense-config.php.tftpl`, run by `terraform_data.pfsense_config` (ADR-0002, proposed) |
| Keep a password | Secrets Manager: the domain admin password in the bootstrap stack, the VPN and pfSense admin passwords in `<environment>-lab-credentials` |
| Remove a lab | `destroy.sh` (`lab-destroy.sh`) |
| Running every check | `make ci` (`tools/harness/ci-local.sh`) |
| Recording a structural decision | `tools/harness/adr.sh` |

## Known gaps

- The lab has not been applied in AWS since the pfSense configuration moved
  to `pfsense-config.php.tftpl`: the pfSense PHP functions it calls, the
  Netgate image's SSH behaviour and the Windows boot scripts are checked by
  syntax only. The apply fails loudly if OpenVPN does not come up.
