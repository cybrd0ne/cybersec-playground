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
| lab project | `projects/<name>/`, the laid-out copy `bootstrap.sh` makes and a person applies | this repository |
| bootstrap stack | `bootstrap-main.tf`, laid out as `projects/<name>/bootstrap/`: state bucket, secrets, execution role, SSM parameters | the `bootstrap/` folder of this repository (the script) |
| user-data template | `*.sh.tftpl`, `*.ps1.tftpl`, rendered by `templatefile()` at plan time | a script that runs as it stands |

## Components

| Component | Path | Responsibility | Talks to |
|---|---|---|---|
| Bootstrap script | `bootstrap/bootstrap.sh` | Checks prerequisites, lays the templates out as a lab project, creates the key pair, applies the bootstrap stack, writes `backend.tf` and `terraform.tfvars` | AWS CLI, Terraform |
| Bootstrap stack | `templates/aws/bootstrap-*.tf` | S3 state bucket (versioned, encrypted, locked), Secrets Manager secrets (domain admin; a VPN secret the lab does not read), execution role, SSM parameters | AWS |
| Root module | `templates/aws/main.tf`, `variables.tf`, `outputs.tf` | Providers, AMI lookups, the domain secret, wiring of the modules | the modules below |
| network | `templates/aws/network-*.tf` | VPC, one public and two private subnets, route tables, default routes through pfSense | pfsense |
| security | `templates/aws/security-*.tf` | Security groups for pfSense, Juice Shop, Windows, VPN clients | network |
| pfsense | `templates/aws/pfsense-*.tf`, `pfsense-config.sh.tftpl` | Firewall with three interfaces (WAN, LAN1, LAN2), Elastic IP, OpenVPN; creates its own VPN secret and reads it at boot | network, security, Secrets Manager |
| juiceshop | `templates/aws/juiceshop-*.tf`, `juiceshop-setup.sh.tftpl` | Juice Shop in Docker on Amazon Linux, private subnet 1 | pfsense |
| windows | `templates/aws/windows-*.tf`, `windows-*-setup.ps1.tftpl` | Domain controller and a domain-joined client, private subnet 2 | pfsense |
| Lab projects | `projects/` (git submodule) | Bootstrapped labs and lab material, in a separate repository | — |
| Development harness | `AGENTS.md`, `docs/process/`, `tools/harness/`, `.claude/` | How changes are made, checked and reviewed; map: `docs/harness-map.html` | — |

```mermaid
flowchart LR
  person([Person]) -->|OpenVPN, management_cidr| pf[pfSense<br/>public subnet, EIP]
  pf -->|LAN1| js[Juice Shop<br/>private subnet 1]
  pf -->|LAN2| dc[Domain controller<br/>private subnet 2]
  pf -->|LAN2| cl[Windows client<br/>private subnet 2]
  cl -.domain join.-> dc
  pf -.VPN secret at boot.-> sm[(Secrets Manager)]
  boot[bootstrap stack] --> sm
  boot --> s3[(S3 state bucket)]
```

## Main flows

1. **Create a lab.** A person runs `bootstrap/bootstrap.sh` with the
   `CYBERSEC_PLAYGROUND_*` environment variables. It copies each template to
   its module path under `projects/<name>/` (the `FILE_MAPPING_*` arrays),
   creates the key pair, applies the bootstrap stack and writes `backend.tf`
   and `terraform.tfvars` from its outputs. The person then runs
   `terraform init`, `plan` and `apply` in `projects/<name>/`.
2. **Use the lab.** The person connects to pfSense over OpenVPN and reaches the
   private subnets through it.
3. **Remove the lab.** `terraform destroy` in the lab project, then in its
   `bootstrap/`.
4. **Change a template.** Branch, edit `templates/aws/`, `make ci` (which lays
   the templates out the same way and validates them), pull request to `main`.

## Invariants

- Only pfSense has a public address; the private subnets route through its
  LAN interfaces (`docs/process/scoped/lab-templates.md`).
- Every template is mapped by `bootstrap.sh`, and the laid-out project passes
  `terraform validate` (`tools/verify.local.sh`).
- Templates are in canonical format (`terraform fmt`, `tools/harness/verify.sh`).
- No state, plan, `.tfvars` or key file is committed (`.gitignore`; the guard
  refuses an agent reading or writing them).
- Decision records close when implemented; their results live in this file,
  the documents it links, or a check (ADR-0001; enforced by
  `tools/harness/adr.sh check`).

## Naming and tags

Lab resources are named `${var.environment}-<role>`, bootstrap stack resources
`${var.project_name}-<role>`. The AWS provider's
`default_tags` in `main.tf` tag every lab resource with `Environment`, `Project`,
`Owner` and `ManagedBy`.

## One way to do it

| Job | The mechanism |
|---|---|
| Lay out a lab project from the templates | `bootstrap/bootstrap.sh` (`FILE_MAPPING_KEYS`, `FILE_MAPPING_VALUES`) |
| Keep a password or VPN credential | Secrets Manager (the domain admin password from the bootstrap stack; the VPN credentials from the pfsense module) |
| Running every check | `make ci` (`tools/harness/ci-local.sh`) |
| Recording a structural decision | `tools/harness/adr.sh` |

## Known gaps

Each of these is to be filed as an issue; replace this sentence with the
issue numbers once they are.

- The private-subnet default routes are declared twice, in
  `network-main.tf` and `pfsense-main.tf`; an apply is expected to fail on the
  second (`RouteAlreadyExists`). Not verified by an apply.
- `management_cidr` defaults to `0.0.0.0/0` in `variables.tf`; only
  `bootstrap.sh` sets a real value.
- The Windows setup templates receive the domain admin password through
  `templatefile()`, so it is readable in the instances' user data.
- `pfsense-config.sh.tftpl` references an unassigned `$nl`; the user-data
  templates are not linted after rendering.
- `README.md` links a `LICENSE` file that does not exist.
- Two VPN secrets exist: the bootstrap stack's (`bootstrap-main.tf`) and the
  pfsense module's (`pfsense-main.tf`); pfSense reads only its own.
- `main.tf` and `bootstrap-main.tf` declare `required_version = ">= 1.0"`,
  while the `backend.tf` that `bootstrap.sh` writes needs 1.11
  (`use_lockfile`).
