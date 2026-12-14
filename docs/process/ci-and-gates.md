# CI, verification and gates

What stands between a change and `main`, and which part of it runs where.
Everything that can run locally runs from the same script CI uses.

## Verification by asset type

`bash tools/harness/verify.sh` (`make verify`) looks at what the repository
holds and runs the verifier for each type it finds. Only tracked and
not-ignored files count, so the `projects/` submodule (a separate repository)
is never verified from here.

| Type | Selected by | Runs |
|---|---|---|
| secrets | always | built-in scan for private keys and token shapes; `gitleaks` when installed (`.gitleaks.toml` leaves `projects/` out) |
| shell | `*.sh`, `.githooks/` | `bash -n`, `shellcheck --severity=warning` |
| json | `*.json` | `jq empty` |
| yaml | `*.yml`, `*.yaml` | `yamllint` |
| workflows | `.github/workflows` | actions pinned to a commit; `actionlint` |
| terraform | `*.tf` | `terraform fmt -check`, and `tflint` when installed, in each directory holding tracked `.tf` files |
| web | `*.html` | `html-validate` or `htmlhint` |
| markdown | `*.md` | `markdownlint` |
| project | `tools/verify.local.sh` | this repository's own checks (below) |

User-data templates rendered by Terraform's `templatefile()` end in `.tftpl`
(`*.sh.tftpl`, `*.ps1.tftpl`): they hold `${...}` placeholders and are not
runnable as they stand, so no shell verifier selects them.

`tools/verify.local.sh` adds what the typed verifiers cannot see:

1. **Bootstrap layout.** Every file in `templates/aws/` is mapped by
   `bootstrap/bootstrap.sh` (or is listed as deliberately unmapped), and every
   mapped file exists.
2. **Terraform validate.** The templates are laid out in a temporary directory
   exactly as `bootstrap/bootstrap.sh` lays them out, then
   `terraform init -backend=false` and `terraform validate` run in the root
   and in `bootstrap/`. Providers are cached under the git directory, so only
   the first run needs the network. Skipped (loudly) when `terraform` is not
   installed.
3. **User-data templates.** Every `*.tftpl` is rendered with sample values
   (`templatefile()`, no provider, no network) and linted: `shellcheck` for
   the Juice Shop script, `php -l` for the pfSense configuration, the
   PowerShell parser for the Windows scripts, the required directives of the
   VPN profile. A missing linter is a SKIP; the CI runner has PHP and
   PowerShell.
4. **Tests.** `tools/tests/test-*.sh`: the guard, decision records and
   adapters, the Pages check, the harness map, and the policy and input
   checks of `bootstrap/lab-user.sh`.

- A verifier whose tool is not installed is reported as **SKIP**. With
  `--strict` it fails.
- `--changed <ref>` verifies only the types among changed files.
  `HARNESS_VERIFY_SKIP="yaml,markdown"` leaves types out for one run.

## The local run and its stamp

`make ci` runs `tools/harness/ci-local.sh`: the harness checks
(`tools/harness/check.sh`), the verification above, and then a **pass stamp**
for exactly the content that was verified, the hash of the whole working tree.

- Commit everything the run saw and the commit's tree equals the stamped tree;
  the commit hook records it as a `Harness-CI-Pass` trailer.
- `.githooks/pre-push` refuses a branch push whose tip has no fresh stamp
  (24 hours). `HARNESS_CI_GATE=off git push` lifts that, visibly.
- `bash tools/harness/review-local.sh` runs an independent reviewer (the
  Claude command-line agent, read-only, or `HARNESS_REVIEW_CMD`) on the
  committed change against `code-review.md` and records a passing verdict on
  the stamp.

## In CI

`.github/workflows/ci.yml` runs one job, `Verify`, on every pull request into
`main` and every push to `main`: it installs the pinned Terraform version and
runs `tools/harness/ci-local.sh`. The submodule is not checked out.

`.github/workflows/pages.yml` publishes `docs/harness-map.html`, and nothing
else, as the GitHub Pages site when it changes on `main`
(`tools/harness/pages-check.sh` decides whether it may).

## Infrastructure is never applied by CI

No workflow holds AWS credentials. `terraform plan` against a real account,
`apply` and `destroy` are run by a person from a bootstrapped project under
`projects/`. An agent runs `fmt` and `validate` only
(`docs/process/scoped/infrastructure.md`).

## Required checks

| Branch | Required |
|---|---|
| `main` | `Verify`, pull request, no force push |

The setting lives on the host (Settings, Rules); a person turns it on.

## Switches and bypasses, all visible

| Switch | Where | Effect |
|---|---|---|
| `HARNESS_CI_GATE=off` | environment of one `git push` | lifts the local stamp check only |
| `--strict` / `HARNESS_VERIFY_STRICT=1` | `verify.sh` | a missing tool fails |
| `HARNESS_VERIFY_SKIP` | environment | leaves verifier types out of one run |

An agent never sets a bypass. It stops and asks.
