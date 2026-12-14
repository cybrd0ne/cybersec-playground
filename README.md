# Cybersecurity Playground Infrastructure

[![Terraform](https://img.shields.io/badge/Terraform-v1.11+-623CE4?style=flat&logo=terraform)](https://www.terraform.io/)
[![AWS](https://img.shields.io/badge/AWS-Cloud-orange?style=flat&logo=amazon-aws)](https://aws.amazon.com/)
[![pfSense](https://img.shields.io/badge/pfSense-Firewall-blue?style=flat)](https://www.pfsense.org/)
[![OWASP](https://img.shields.io/badge/OWASP-JuiceShop-red?style=flat&logo=owasp)](https://owasp-juice.shop/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

A comprehensive Terraform-based AWS infrastructure for cybersecurity training and penetration testing exercises. This lab environment provides a realistic, segmented network architecture with vulnerable applications and enterprise services for hands-on security education.
Using boostrap process multiple projects can be created using separate config files.

## 🧭 Harness map

**[Harness map](https://cybrd0ne.github.io/cybersec-playground/)** shows how
changes to this repository are made, checked and reviewed: the agent
instructions, working rules, skills, guards, the local gate, CI, and the checks
that keep the lab templates valid (bootstrap file mapping, `terraform fmt`,
`terraform validate` of the laid-out lab). The page is
[`docs/harness-map.html`](docs/harness-map.html), published on GitHub Pages by
the `pages` workflow whenever it changes on `main`. Open it from a clone with:

```bash
open docs/harness-map.html      # macOS; xdg-open on Linux
```

Instructions for AI coding agents are in [`AGENTS.md`](AGENTS.md); the
current design is in [`ARCHITECTURE.md`](ARCHITECTURE.md).

## 🏗 Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                         Internet                            │
└─────────────────────┬───────────────────────────────────────┘
                      │
┌─────────────────────────────────────────────────────────────┐
│                    AWS VPC (10.0.0.0/16)                   │
│                                                             │
│  ┌─────────────┐    ┌─────────────────────────────────────┐ │
│  │ Public      │    │        Internet Gateway            │ │
│  │ Subnet      │◄───┤                                     │ │
│  │ 10.0.1.0/24 │    └─────────────────────────────────────┘ │
│  │             │                                           │
│  │ ┌─────────┐ │                                           │
│  │ │pfSense  │ │                                           │
│  │ │Firewall │ │                                           │
│  │ │3 x ENI  │ │                                           │
│  │ └─────────┘ │                                           │
│  └─────────────┘                                           │
│         │                    │                             │
│  ┌─────────────┐       ┌─────────────┐                     │
│  │ Private     │       │ Private     │                     │
│  │ Subnet 1    │       │ Subnet 2    │                     │
│  │ 10.0.2.0/24 │       │ 10.0.3.0/24 │                     │
│  │             │       │             │                     │
│  │┌───────────┐│       │┌───────────┐│                     │
│  ││JuiceShop  ││       ││Windows DC ││                     │
│  ││Docker     ││       ││10.0.3.30  ││                     │
│  ││10.0.2.20  ││       │└───────────┘│                     │
│  │└───────────┘│       │┌───────────┐│                     │
│  └─────────────┘       ││Windows    ││                     │
│                        ││Client     ││                     │
│                        ││10.0.3.20  ││                     │
│                        │└───────────┘│                     │
│                        └─────────────┘                     │
└─────────────────────────────────────────────────────────────┘
```

## ✨ Features

### 🔥 pfSense Firewall and VPN
- **Multi-interface**: three network interfaces for WAN, LAN (Juice Shop) and LAN2 (Windows domain)
- **OpenVPN remote access**: configured by Terraform at deploy time; the client profile is written for you
- **Management**: SSH and the web interface only from your own address
- **NAT**: the private subnets reach the internet through pfSense

### 🧃 OWASP Juice Shop
- **Vulnerable web application**: OWASP Top 10 vulnerabilities
- **Docker on Amazon Linux 2023**: starts once pfSense gives it internet access

### 🪟 Windows Active Directory
- **Domain controller**: Windows Server 2022, new forest, DNS
- **Domain member**: a second Windows Server joined to the domain
- **Training account**: a deliberately weak domain user named after the VPN user
- **No password in user data**: both hosts read the domain admin password from Secrets Manager at boot

### 🌐 Network
- **VPC isolation**: one VPC (10.0.0.0/16), one public and two private subnets
- **Single entry point**: only pfSense has a public address; everything else is reached over the VPN

## 📋 Prerequisites

- An AWS account and the AWS CLI with credentials for it
- A subscription to **pfSense Plus** in the AWS Marketplace (once per account)
- Terraform 1.11 or later, `jq`, `curl`
- An OpenVPN client: Tunnelblick or OpenVPN Connect (macOS), OpenVPN GUI (Windows), `openvpn` (Linux)

## 🚀 Quick Start

```bash
git clone --recurse-submodules https://github.com/cybrd0ne/cybersec-playground.git
cd cybersec-playground

# 0. A temporary IAM user for this lab, with your administrator profile
bootstrap/lab-user.sh create --admin-profile <admin> --project my-lab
export AWS_PROFILE=lab

# 1. Lay out a lab project and create its bootstrap stack (state bucket, domain admin secret)
CYBERSEC_PLAYGROUND_PROJECT=my-lab bash bootstrap/bootstrap.sh

# 2. Create the lab (asks before applying)
cd projects/my-lab
./deploy.sh

# 3. Connect: import my-lab-vpn.ovpn into your OpenVPN client
terraform output -raw vpn_password
terraform output -raw next_steps

# 4. Remove everything when you are done, then the temporary user
./destroy.sh
cd ../.. && bootstrap/lab-user.sh delete --admin-profile <admin>
```

`bootstrap.sh` takes its settings from `CYBERSEC_PLAYGROUND_*` environment
variables ([bootstrap/README.md](bootstrap/README.md)). The deployment guide
that comes with every lab project, including timings, troubleshooting and
what `destroy.sh` removes, is
[templates/aws/DEPLOYMENT_GUIDE.md](templates/aws/DEPLOYMENT_GUIDE.md).

## 🔧 Access

| Target | Address | From |
|---|---|---|
| OpenVPN | `<pfsense_public_ip>:1194/udp` | anywhere |
| pfSense web interface, SSH | `https://<pfsense_public_ip>`, `admin@<pfsense_public_ip>` | your address (`management_cidr`) |
| Juice Shop | `http://10.0.2.20:3000` | the VPN |
| Domain controller | `10.0.3.30` (RDP, LDAP, DNS, SMB, Kerberos) | the VPN |
| Windows client | `10.0.3.20` (RDP) | the VPN |

## 🎯 Lab Exercises

### Network Security
- [ ] Configure pfSense firewall rules
- [ ] Set up site-to-site VPN connections
- [ ] Implement network access control (NAC)
- [ ] Monitor network traffic with pfSense logs

### Web Application Security
- [ ] Complete OWASP JuiceShop challenges
- [ ] Perform automated vulnerability scanning
- [ ] Test web application firewall (WAF) rules
- [ ] Practice SQL injection and XSS attacks

### Active Directory Security
- [ ] Enumerate domain users and computers
- [ ] Test Kerberos authentication attacks
- [ ] Practice privilege escalation techniques
- [ ] Implement security hardening measures

### Penetration Testing
- [ ] Conduct network reconnaissance
- [ ] Perform lateral movement exercises
- [ ] Test social engineering scenarios
- [ ] Document findings and remediation steps

## 💰 Cost

The lab costs money only while it exists. It runs four instances (pfSense
t3.medium, Juice Shop t3.small, domain controller t3.medium, Windows client
t3.small), about 100 GB of gp3 storage and an Elastic IP. On top of that
comes the pfSense Plus Marketplace software fee, which is shown on the
subscription page. Check current prices on the AWS pricing pages for your
region.

- Run `./destroy.sh` when you finish a session. It removes the lab, sweeps
  billable leftovers and destroys the bootstrap stack.
- `./destroy.sh --keep-bootstrap` keeps only the state bucket and the domain
  secret (about USD 0.40 a month for the secret).
- Set an AWS Budgets alert for the account.

## 📁 Repository Structure

| Path | Holds |
|---|---|
| `bootstrap/bootstrap.sh` | lays out a lab project, creates its bootstrap stack, writes `backend.tf` and `terraform.tfvars` |
| `templates/aws/` | the flat source of every lab: `<module>-main.tf`, `-variables.tf`, `-outputs.tf`, user-data and configuration templates (`*.tftpl`), `lab-deploy.sh`, `lab-destroy.sh` |
| `projects/` | git submodule with the lab projects (a separate repository) |
| `docs/harness-map.html` | the development harness map |

`bootstrap.sh` copies each template to its module path: `pfsense-main.tf`
becomes `modules/pfsense/main.tf`, `pfsense-config.php.tftpl` becomes
`modules/pfsense/scripts/pfsense-config.php`, `lab-destroy.sh` becomes
`destroy.sh`.

## 🤝 Contributing

We welcome contributions to improve this cybersecurity lab infrastructure!

### How to Contribute
1. **Fork the Repository**: Click the fork button on GitHub
2. **Set up the clone once**: `make install-hooks` (commit and push checks)
3. **Create Feature Branch**: `git checkout -b feature/amazing-feature`
4. **Make Changes**: Implement your improvements in `templates/aws/` or `bootstrap/`
5. **Verify**: `make ci` (formatting, secrets scan, shellcheck, bootstrap mapping and `terraform validate`; no AWS account needed)
6. **Commit Changes**: conventional commits, e.g. `git commit -m 'feat(pfsense): add a VPN client export'`
7. **Push to Branch**: `git push origin feature/amazing-feature`
8. **Open Pull Request** against `main`; the `Verify` check must pass

The full workflow is in [`docs/process/git-workflow.md`](docs/process/git-workflow.md).

### Contribution Guidelines
- Follow Terraform best practices and formatting
- Update documentation for new features
- Test changes in isolated AWS account
- Include example configurations
- Add appropriate security considerations

## 📜 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## ⚠ Disclaimer

This infrastructure is designed for educational and testing purposes only. The deployed applications contain intentional vulnerabilities and should never be exposed to public networks or used in production environments. Always follow responsible disclosure practices and obtain proper authorization before conducting security testing.

## 🙏 Acknowledgments

- [OWASP JuiceShop](https://owasp-juice.shop/) - Vulnerable web application
- [pfSense](https://www.pfsense.org/) - Open source firewall
- [HashiCorp Terraform](https://www.terraform.io/) - Infrastructure as Code
- [AWS](https://aws.amazon.com/) - Cloud infrastructure platform
- Cybersecurity community for educational resources

## 📞 Support

- **Issues**: [GitHub Issues](https://github.com/cybrd0ne/cybersec-playground/issues)
- **Discussions**: [GitHub Discussions](https://github.com/cybrd0ne/cybersec-playground/discussions)
- **Documentation**: [Deployment guide](templates/aws/DEPLOYMENT_GUIDE.md)

---

**Happy Learning! 🎓🔐**
