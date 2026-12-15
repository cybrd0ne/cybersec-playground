# Cybersecurity lab project

This directory is one lab, laid out by `bootstrap/bootstrap.sh` from the
templates of the cybersec-playground repository. It holds intentionally
vulnerable hosts: use it for authorized training only, and remove it when you
are done.

| Path | Holds |
|---|---|
| `main.tf`, `variables.tf`, `outputs.tf` | the lab: network, security groups, pfSense with OpenVPN, Juice Shop, Windows domain |
| `modules/` | one folder per part, with the user-data and configuration scripts in `scripts/` |
| `bootstrap/` | the bootstrap stack: state bucket and domain admin secret |
| `terraform.tfvars`, `backend.tf` | written by `bootstrap.sh` (`terraform.tfvars` is never committed) |
| `deploy.sh`, `destroy.sh` | create the lab; remove the lab and the bootstrap stack |

```bash
./deploy.sh      # create the lab, then follow the printed next steps
./destroy.sh     # remove everything
```

The full guide (connecting over the VPN, timings, troubleshooting) is
[`docs/DEPLOYMENT_GUIDE.md`](docs/DEPLOYMENT_GUIDE.md). Change the templates
in the repository, not here: a new bootstrap run copies them again.
