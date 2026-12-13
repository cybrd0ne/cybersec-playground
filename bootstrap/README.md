# Bootstrap

`bootstrap/bootstrap.sh` turns the flat templates in `templates/aws/` into a
lab project under `projects/<name>/` and creates what the lab needs before it
can be deployed. Run it from the repository root (or from `bootstrap/`).

```bash
CYBERSEC_PLAYGROUND_PROJECT=my-lab bash bootstrap/bootstrap.sh
cd projects/my-lab && ./deploy.sh
```

## What it does

1. Checks for the AWS CLI (with working credentials), Terraform, `jq` and `curl`.
2. Detects your public address for `management_cidr` and asks you to confirm
   it. pfSense SSH and its web interface accept only this address.
3. Generates the domain administrator password unless you set one.
4. Copies every template to its place in `projects/<name>/` (the
   `FILE_MAPPING_KEYS` and `FILE_MAPPING_VALUES` arrays): `<module>-main.tf`
   to `modules/<module>/main.tf`, the `*.tftpl` scripts to
   `modules/<module>/scripts/`, `lab-deploy.sh` and `lab-destroy.sh` to
   `deploy.sh` and `destroy.sh`.
5. Applies the **bootstrap stack** in `projects/<name>/bootstrap/` after asking:
   an S3 bucket for the lab's Terraform state (versioned, encrypted, public
   access blocked), a Secrets Manager secret with the domain administrator
   password, an IAM role and SSM parameters. Its own state stays local in that
   folder.
6. Writes `projects/<name>/backend.tf` (state in that bucket, S3 native
   locking) and `projects/<name>/terraform.tfvars`.

The lab itself (`./deploy.sh`) creates the SSH key pair, the VPN certificates
and passwords; `./destroy.sh` removes the lab and then the bootstrap stack.
See [templates/aws/DEPLOYMENT_GUIDE.md](../templates/aws/DEPLOYMENT_GUIDE.md).

## Settings

| Variable | Default | Meaning |
|---|---|---|
| `CYBERSEC_PLAYGROUND_PROJECT` | `aws-cybersec-lab` | project folder and the lab's `environment` (2-31 lower-case letters, digits, hyphens) |
| `CYBERSEC_PLAYGROUND_AWS_REGION` | `eu-west-1` | region of the lab and the bootstrap stack |
| `CYBERSEC_PLAYGROUND_MANAGEMENT_IP` | detected | your public IPv4 address |
| `CYBERSEC_PLAYGROUND_DOMAIN_NAME` | `cybersec.local` | Active Directory domain |
| `CYBERSEC_PLAYGROUND_DOMAIN_ADMIN_PASSWORD` | generated | domain administrator password (must meet the Windows complexity policy) |
| `CYBERSEC_PLAYGROUND_VPN_USERNAME` | `cybersec-vpnuser` | OpenVPN user, also the deliberately weak domain account |
| `CYBERSEC_PLAYGROUND_OWNER` | your login name | `Owner` tag |

## Before the first run

- Subscribe to **pfSense Plus** in the AWS Marketplace for the account.
- Credentials whose permissions cover EC2 and VPC, IAM roles and instance
  profiles, S3, Secrets Manager and SSM parameters in the region.

## Files it writes

`projects/<name>/terraform.tfvars` and `projects/<name>/bootstrap/terraform.tfvars`
hold the settings, the second one the domain administrator password; both are
mode 600 and ignored by git. Keep the bootstrap folder: `destroy.sh` needs its
state to remove the bootstrap stack.
