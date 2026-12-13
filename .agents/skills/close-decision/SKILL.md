---
name: close-decision
description: Close an accepted decision record (ADR) once its decision is implemented — write the result into the current-state documents or a check, then archive the record. Use in the PR that completes the implementation, when adr.sh check reports a stale Accepted record, or when sweeping open records. Also covers rejecting and superseding a record.
---

# close-decision

Rule: `docs/process/decision-records.md`. Closing moves the knowledge from the
record, which nobody will load again, to the place sessions do read.

## 1. Confirm it is closable

```bash
bash tools/harness/adr.sh list
```

Read the record. Verify its **Closes-when** condition by observation: run the
check, read the code, cite what you saw (`docs/process/evidence-based-claims.md`).
If it is only partly true, do not close: say what is missing, or propose
splitting the record.

## 2. Give the result a home

Choose the strongest that fits; more than one is fine.

| The decision is | Write it into |
|---|---|
| A constraint a machine can check | A test, lint rule, hook or CI check; put `ADR-NNNN` in its comment |
| What the system is | `ARCHITECTURE.md` or the area document it links |
| How work is done here | `docs/process/<rule>.md`, or one line in `AGENTS.md` (ask first) |
| Fully expressed by the code | A header comment on the code path |

Write a fact about the system in the present tense, with `(ADR-NNNN)` beside
it. No "previously", no "we decided", no date. If an earlier statement is now
wrong, replace it; do not leave both.

## 3. Close

```bash
bash tools/harness/adr.sh close <n> --outcome <path> [--outcome <path>]
bash tools/harness/check.sh
```

The tool refuses when no outcome cites the record. It sets the status and the
date, moves the file to `docs/adr/closed/` and regenerates both indexes.

## 4. Report

`ADR-NNNN · title · Closed · result lives in <path>` in the PR body.

## Other endings

- **Not doing it:** `adr.sh reject <n> --reason "<one line>"`.
- **Replaced by a later decision:** when record `<m>` closes and rewrites the
  current-state text, `adr.sh supersede <n> --by <m>`.
- **Never** edit a closed record's text or append an amendment to any record.
