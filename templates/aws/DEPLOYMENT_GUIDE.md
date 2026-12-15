# Lab deployment guide

How to create the lab, connect to it over OpenVPN, and remove it. This file
is copied into every lab project as `docs/DEPLOYMENT_GUIDE.md`; the commands
run from the lab project directory (`projects/<name>/`) that
`bootstrap/bootstrap.sh` created.

## What gets created

| Part | Where | Notes |
|---|---|---|
| pfSense Plus | public subnet, Elastic IP | firewall, NAT for the private subnets, OpenVPN server |
| OWASP Juice Shop | private subnet 1, `.20` | Docker on Amazon Linux 2023, port 3000 |
| Domain controller | private subnet 2, `.30` | new forest, DNS |
| Windows client | private subnet 2, `.20` | joins the domain |
| Key pair, VPN PKI, passwords | Terraform | the SSH key and VPN profile are written next to `main.tf` |

Only pfSense has a public address. Its SSH and web interface accept
connections from `management_cidr` (your address) only; OpenVPN accepts
connections from anywhere and authenticates with the CA, the tls-auth key and
a username and password.

## Before the first deploy

- A subscription to **pfSense Plus** in the AWS Marketplace, accepted once
  for the account. Without it the apply fails when it launches pfSense.
- `terraform` 1.11 or later, the AWS CLI with credentials, and an OpenVPN
  client (Tunnelblick or OpenVPN Connect on macOS). The repository's
  `bootstrap/lab-user.sh` creates a temporary IAM user limited to one lab;
  see its `bootstrap/README.md`.

## Deploy

```bash
./deploy.sh            # terraform init, plan, asks, apply, prints the next steps
```

The apply waits for pfSense to boot (it reads the console log) and for SSH
to answer, and stops with the reason after three SSH attempts 20 seconds apart.
It then configures pfSense over SSH: interfaces,
certificates, the OpenVPN server, the VPN user, firewall rules. It fails if
OpenVPN is not listening afterwards, and `terraform apply` can be run again
safely after a failure.

| Ready | About |
|---|---|
| VPN | when the apply finishes (10-15 minutes) |
| Juice Shop | 5 minutes later (it waits for internet access through pfSense, then pulls the image) |
| Domain controller | 30-45 minutes (promotion and reboot) |
| Windows client in the domain | after the domain controller, plus a reboot |

## Connect

```bash
terraform output vpn_profile_path         # import this .ovpn into Tunnelblick or OpenVPN Connect
terraform output -raw next_steps          # addresses of everything below
```

The profile is self-contained: it carries the CA, a client certificate and
key, the tls-auth key and the VPN username and password, so the client asks
for nothing. In Viscosity, a profile imported from an older version of this
file hangs at "Authenticating": tick Edit, Authentication, "Use
Username/Password authentication" (the stored credentials are then used).
The server requires both the certificate and the password. Keep
the file private (mode 600; `destroy.sh` removes it); `terraform output -raw
vpn_password` shows the password if a client wants it typed.

Over the VPN (only the lab subnets go through the tunnel):

| Target | How |
|---|---|
| Juice Shop | `http://10.0.2.20:3000` |
| Domain controller, Windows client | RDP to `10.0.3.30`, `10.0.3.20` as `<domain>\Administrator` |
| Juice Shop shell | `ssh -i <environment>-ssh.pem ec2-user@10.0.2.20` |
| pfSense web interface | `https://<pfsense_public_ip>` from your address, user `admin`, `terraform output -raw pfsense_admin_password` |

The domain administrator password is in the bootstrap stack's secret:

```bash
terraform -chdir=bootstrap output -raw get_domain_password | sh
```

The VPN pushes the domain controller (then pfSense) as DNS server and the
domain as search domain, so domain names resolve once the domain controller
is up.

## Remove everything

```bash
./destroy.sh                 # the lab, then the bootstrap stack; asks for the environment name
./destroy.sh --keep-bootstrap  # the lab only (the state bucket and domain secret stay, about USD 0.40 a month)
./destroy.sh --dry-run       # what would be destroyed or swept
```

`destroy.sh` runs `terraform destroy` (retried once), then deletes anything
still tagged with the lab's `Environment` that costs money: instances,
Elastic IPs, volumes, network interfaces, the lab's key pair and credentials
secret. It then destroys the bootstrap stack (the state bucket with every
object version, the domain secret, its IAM role and SSM parameters) and lists
whatever AWS still reports with the lab's tags. Secrets are deleted without
a recovery window.

The Marketplace subscription costs nothing while no pfSense instance runs;
cancel it in the AWS Marketplace console if you will not deploy again.

## Troubleshooting

| Symptom | Look at |
|---|---|
| `pfsense-wait: FAILED: ... management_cidr is ...` | your address changed: put the address it names into `management_cidr` in `terraform.tfvars`, run `./deploy.sh` again |
| `pfsense-wait: FAILED: ... pfSense blocks it` | open the EC2 serial console (an administrator enables it once: `aws ec2 enable-serial-console-access`), choose 8 (Shell): `pfctl -t sshguard -T show` lists blocked addresses, `pfctl -t sshguard -T flush` clears them; `pfctl -sr \| grep -E 'port = (ssh\|https)'` shows the WAN rules. Then run `./deploy.sh` again |
| `pfsense-wait: FAILED: ... did not report 'Bootup complete'` | `aws ec2 get-console-output --instance-id <id> --latest --output text` |
| `lab-config: ERROR ...` in the apply output | the message names the step; run `terraform apply` again after fixing it |
| VPN hangs at "Authenticating"; pfSense logs `Auth Username/Password was not provided by peer` | the client did not send the credentials: enable username/password authentication in the client (Viscosity: Edit, Authentication) |
| VPN connects, lab unreachable | pfSense: Status, OpenVPN and Firewall, Rules, OpenVPN; the security groups allow the VPN network |
| Juice Shop not answering | `/var/log/juiceshop-setup.log`, `sudo docker logs juice-shop` on the host |
| Domain not ready | `C:\LabSetup\dc-setup.log`, `C:\LabSetup\dc-post-promotion.log` on the domain controller |
| Client not in the domain | `C:\LabSetup\client-setup.log` on the client |
| Windows password for the first login | client: EC2 console, Connect, RDP client, Get password, with `<environment>-ssh.pem`; domain controller: the domain administrator password (its setup replaces the local one) |
