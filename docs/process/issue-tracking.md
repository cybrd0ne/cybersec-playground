# Issues are the record of pending work

Applies to every task. When work on one thing surfaces a separate thing (a
bug, a gap, deferred work, a stub, a risk, a "we should also"), that finding is
not handled until it is captured. A sentence in a chat does not survive the
session; an issue does.

## 1. When to open an issue

Open one when the finding is actionable, outside the current change and worth
doing later. **The bar** — at least one of:

- it changes a result (wrong output, a false pass, data lost or misrouted);
- it carries a security or operational risk;
- it fails or blocks a run, a deploy or a push;
- it needs its own PR.

Below the bar (a stale comment, wording, an unused import, a nit):

- fix it in the current change if that change already touches the file;
- otherwise add one line to the tracking issue for that area, with the file
  and the fix;
- not worth a line: drop it.

A review finding of Medium or above is never below the bar: it is fixed in the
change or gets its own issue. A flaky test gets a comment on its issue with the
run and the failing case, and its own issue when it fails again or blocks a
push.

Do not open an issue for work finished in the same session, for a question
with no action, or for something already tracked.

## 2. Search first

```bash
gh issue list --search "<keywords>" --state all --limit 20
```

An open match gets a comment with the new evidence. A closed one that is a
problem again is reopened with a comment.

## 3. What an issue contains

1. **Title** — component and problem, searchable.
2. **Context** — what was being done when it surfaced, where it lives.
3. **Evidence** — per `evidence-based-claims.md`; or "insufficient evidence"
   and what to check.
4. **Impact** — what breaks, what is at risk.
5. **Proposed fix and acceptance criteria** — a checklist of what done means,
   so a later session can start without re-deriving the scope.
6. **Related** — the branch, PR, issue or `ADR-NNNN` it came from.

Use existing labels; propose a new label, do not invent one.

## 4. Standing authorization and its limits

Opening an issue for a qualifying finding, and commenting on one, needs no
permission each time. Still report the finding in the session. Group related
findings into one well-scoped issue. Do not close or edit issues you were not
asked to work on.

## 5. Closing the loop

- The change that resolves an issue references it (`Closes #N`, `Refs #N`).
- A stub in code or documents carries its issue number in the same change:
  `[STUB: <reason> #N]`. No stub without one.
- A finding that is a structural decision needs a record
  (`decision-records.md`); the issue may track the work.
- An issue never replaces what the current change owes: its own tests, its own
  documents, its own verification.

End a session by naming the issues it opened.
