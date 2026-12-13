---
name: issue-sweep
description: Work a queue of open issues oldest-first, one issue at a time, each re-verified against the freshly fetched base branch before any plan exists, each ending as one branch and one pull request. Use only when a person explicitly asks to sweep or work through the issue backlog; the invocation settles the base branch, filters, push authorization and stop conditions once.
disable-model-invocation: true
---

# issue-sweep

Run only on a person's explicit request: the request, with the contract of §1,
is the authorization for this run. It sequences the project's rules; it
replaces none of them.

What it prevents: a backlog worked in one long session fills the context with
analysis, loses track of what other sessions already fixed, and starts
competing fixes on files that are mid-change elsewhere.

## 1. The contract — settled once, before any action

Ask for every blank field in **one** question, then do not ask again.

| Field | Default |
|---|---|
| Base branch | the base of the last five merged PRs; ask if they differ |
| Push and open PRs | ask — this changes the shape of the run |
| Close issues found already fixed | no; comment with the evidence instead |
| Labels to include or exclude | all open issues |
| Issue numbers to skip | none |
| Maximum number of issues | until the queue is empty or a stop fires |

Stops, always on: base branch CI failing at the start; three consecutive
issues blocked; authentication to the host lost.

## 2. Per issue

1. **Fetch the base** and read the issue in full, with its comments.
2. **Re-verify against today's base**, read-only: does the problem still
   exist? Cite what you read or ran. Search open PRs and branches for work on
   the same paths.
   - Already fixed: comment with the commit or PR that fixed it; next issue.
   - Someone else is on it, or its paths are mid-change in an open PR: comment,
     skip.
   - Cannot be reproduced or decided: comment with what is missing; skip.
3. **Fit check** (`docs/process/fit-gate.md`). A DEVIATES is not worked: comment
   the deviation question on the issue; next issue.
4. **Branch from the fetched base** (`docs/process/git-workflow.md`).
5. **Do the work.** A small fix inline; a multi-part one with a plan file in
   `docs/plans/`.
6. **Verify and review**: `make ci`, then round 0 of the `review-round` skill.
7. **Publish**, if authorized: push the branch, open the PR against the base
   with `Closes #N`, the fit line, what was verified and the review verdict.
   Otherwise leave the branch committed and report where it is.
8. **Record one line of state** in a plan file, `issue-sweep.md` under `docs/plans/`: issue, outcome,
   branch or PR, anything owed. Keep analysis out of the conversation; the
   plan file is what a resumed session reads.

## 3. Rules

- One issue, one branch, one PR. Never batch unrelated issues.
- Never merge. Never push to the base branch. Never bypass a check.
- A finding outside the issue being worked becomes its own issue
  (`docs/process/issue-tracking.md`), not extra scope.
- Two issues in parallel only when their path sets are disjoint; otherwise
  serial.

## 4. End of run

Report a table: issue, outcome (PR opened, already fixed, skipped and why,
blocked on what), link. List what needs a person. Delete
the plan file once every row is closed or handed over.
