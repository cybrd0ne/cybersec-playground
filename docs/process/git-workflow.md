# Git workflow — working branch, pull request, main

## The flow

```
feature/<name>, fix/<name>, docs/<name>, chore/<name>
        │  pull request, CI green
        ▼
      main        the default branch; what bootstrap/bootstrap.sh deploys from
```

- Nobody, person or agent, pushes to `main`. It changes by pull request only,
  after the `Verify` check passes.
- One concern per pull request; squash or merge.
- `main` works at every commit: a person can clone it and run
  `bootstrap/bootstrap.sh` against a fresh AWS account.
- A release, when one is cut, is a tag on `main`: `vMAJOR.MINOR.PATCH`
  (semver). Tags are never moved or deleted.
- An agent opens pull requests and does not merge them unless a person
  delegated that merge (`review-response.md`).
- `projects/` is a submodule pointing at a separate repository. A change to a
  lab project is committed there; this repository only moves the submodule
  pointer, in its own pull request.

## Commits

- Conventional commits: `feat:`, `fix:`, `docs:`, `refactor:`, `test:`,
  `chore:`, `security:`, `perf:`, `build:`, `ci:`, with an optional scope
  (`fix(pfsense): ...`). A change that breaks a variable, output or the
  bootstrap environment contract has `!` after the type or
  `BREAKING CHANGE:` in its body.
- The message says what changed and why, for a reader with no access to the
  session (`neutral-authoring.md`).
- Sign commits (`git config commit.gpgsign true`).
- No secrets, keys, tokens, `.tfvars` or state files, ever. CI secrets are
  referenced by name only.
- Never write a `Harness-CI-Pass` trailer by hand; the commit hook removes it
  and writes the real one (`ci-and-gates.md`).

## Before a push

1. `make ci` on the tree you will push. It ends by stamping that exact content.
2. Commit **all** of it. A partial commit is a different tree and has no stamp.
3. For a non-trivial change, round 0 of `review-response.md`:
   `bash tools/harness/review-local.sh`.
4. Push the branch and open the pull request against `main`.

Never rewrite pushed history, move a tag or bypass a required check
(`--no-verify`, an admin merge). When a push would need a bypass, stop and ask.

## Enforcement

| Where | What | Covers |
|---|---|---|
| `tools/harness/guard.sh` through the Claude Code hook | Refuses an agent's direct push to `main`; reading or editing secret material, `.tfvars`, state and key files (`tools/harness/env-check.sh` says whether a key is set, never its value); a live-looking key in a write or a command; a deletion outside the project | Claude Code sessions |
| `.githooks/pre-push` (`make install-hooks`, once per clone) | No direct push to `main`; release tag names; the pushed tip carries a fresh pass stamp | Every tool and person on that clone |
| `.githooks/commit-msg` | Conventional subject; writes the pass trailer | Same |
| CI (`ci-and-gates.md`) | Harness checks and verification by asset type | Every pull request and push to `main` |
| Branch protection on the host | Pull-request-only `main`, `Verify` required | Everyone, once a person turns it on |

The host's branch protection is the control. The hooks tell the author before
the host does.

## Setting up a clone

```bash
git clone --recurse-submodules <repository URL>
make install-hooks                      # core.hooksPath=.githooks
git config commit.gpgsign true          # sign commits
git remote set-head origin --auto       # origin/HEAD follows the default branch
```
