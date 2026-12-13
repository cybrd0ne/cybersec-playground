# ADR-0001 — Decision records close when implemented

- Status: Closed
- Date: 2026-12-08
- Outcome: docs/process/decision-records.md, ARCHITECTURE.md, tools/harness/adr.sh
- Closed: 2026-12-08
- Closes-when: `docs/process/decision-records.md` states the lifecycle and `tools/harness/adr.sh check` enforces it in CI

## Context

A decision log kept as living documentation grows without bound: every record
stays in the reading path, and records that are amended in place accumulate
their own history. Sessions then spend their context on how the system got
here instead of what it is, and people stop reading the log.

The established guidance on decision records already says a record is short
and immutable, and that the log is not the description of the system. It says
nothing about taking implemented records out of the reading path.
Change-proposal workflows do: a proposal is merged into the living
specification when applied, then archived.

## Options considered

1. **Records have a lifetime: open while proposed or being implemented, closed
   into an archive once the result is written into the current-state
   documents or a check** — the reading path stays bounded by the number of
   decisions in flight; the description of the system has one home.
2. **Keep every accepted record in the reading path, superseding as needed** —
   the common practice; the log only grows, and the current state has to be
   reconstructed by reading it in order.
3. **Consolidate records by domain and amend them in place** — fewer files,
   but each file grows with every amendment and mixes history with the current
   rule.
4. **No records; decisions live in PR descriptions** — nothing to maintain,
   and nothing to find when someone asks why.

## Decision

We keep a decision record open only until its decision is implemented, then
write the result into the current-state documents or an enforcing check and
archive the record, which is never amended.

## Consequences

- A session reads the current-state documents and the few open records. The
  archive is opened only to trace a cited record.
- Closing costs a step: the result must be given a home that cites the record
  before the tool will archive it.
- The current-state documents carry the load and must be kept true; a stale
  one now misleads more than a stale record would.
- Reasoning for an old decision is one hop away (the cited id) instead of
  inline.
- A changed decision needs a new record even when the change is small.

## Evidence

- `docs/process/decision-records.md` — the lifecycle, the homes for a result,
  the budgets
- `tools/harness/adr.sh` `cmd_close`, `cmd_check` — the enforcement
