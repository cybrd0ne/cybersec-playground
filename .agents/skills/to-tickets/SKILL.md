---
name: to-tickets
description: Turn a settled plan, spec or design conversation into issues on the project's tracker — thin end-to-end slices, each one pull request with a command that proves it done, linked by what blocks what, ready for issue-sweep or a person. Start only when a person asks for it; it writes to the issue tracker.
disable-model-invocation: true
---

# to-tickets

Run only on a person's request: it publishes to the tracker. Rules it applies:
`docs/process/fit-gate.md`, `docs/process/issue-tracking.md`,
`docs/process/neutral-authoring.md` (no real hostnames or names in an issue).

What it prevents: a plan that lives only in one session, and a backlog of
issues too big or too vague for an agent to pick up cold.

## 1. Check the plan is settled

- State the fit classification in one line. DEVIATES, or a decision still
  open: stop and settle it with the person first; a structural decision gets
  a record (`record-decision`) before tickets.
- Read `ARCHITECTURE.md` and the open records the plan touches.
- Search the tracker for work already filed (`issue-tracking.md` §2); reuse
  or link it rather than filing it twice.

## 2. Cut slices

Each ticket is one pull request that:

- delivers something that works end to end and can be shown, not one layer;
- leaves the base branch working when merged alone;
- has a `done when`: a command and what it prints;
- fits one cold session by an agent that read only the ticket and the files it
  names, with no design question left.

Order: preparatory refactoring first; a contract before its consumers; a wide
change as expand, migrate in batches, contract. Split a ticket that fails the
sizing test; merge two that cannot be shown apart.

## 3. Agree the list before publishing

Show a numbered draft, one line each: title · what it delivers · done when ·
blocked by. Ask about size, order and the blocking edges; revise until the
person approves. Nothing is published before that.

When more than three tickets come from one plan, add a parent issue: Problem,
Outcome, Decisions (with record numbers), Out of scope, How it is verified.

## 4. Publish

In dependency order, so every "blocked by" refers to an issue that exists:

```bash
gh label list --limit 100                    # use existing labels; ask before creating one
gh issue create --title "<title>" --body-file <file> [--label <label>]
```

Body of each ticket:

```markdown
## Outcome
<what works after this PR, in one or two sentences>

## Read first
<parent issue, decision records, the files to start from>

## Done when
`<command>` prints `<expected>`

## Out of scope
<what a later ticket does>

Blocked by: #<n>, #<m>
```

The `Blocked by:` line is always written: it is what `issue-sweep` and a
person read. Where the tracker also supports native links (GitHub sub-issues
for a parent, issue dependencies for blocking), add them too, and check one
with a read call before reporting them as made.

Never close or rewrite the parent beyond linking its children; never start
implementing in the same run.

## 5. Report

| # | Title | Blocked by | Labels |
|---|---|---|---|

Then the next step: `issue-sweep` for the unblocked ones, or a person.
