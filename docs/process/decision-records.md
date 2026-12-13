# Decision records — opened like an issue, closed when implemented

Applies to every change that makes or reverses a **structural decision**: one
where "why is it this way?" cannot be answered from the code alone. A module or
service boundary, an engine or framework, a protocol, a contract between
components, a naming scheme, a repository split, a working-process rule.
Routine fixes, refactors with no interface change, dependency bumps and
content added through an existing extension point are not decisions.

## The model

A decision record (ADR) is a **proposal with a lifetime**, not a growing
document. Two places hold two different things:

| Place | Holds | Grows? |
|---|---|---|
| `docs/adr/` | Open records: proposed, or accepted and being implemented | No: bounded by the open budget |
| `ARCHITECTURE.md`, `docs/architecture/*`, `docs/process/*`, tests and checks | **What is true now**, each statement citing the `ADR-NNNN` that decided it | Only as the system grows |
| `docs/adr/closed/` | The archive: reasoning of closed records, one line each in its index | Yes, but nobody loads it |

The decision log is not the description of the system. A session learns how
the system works from the current-state documents and learns what is being
decided from the few open records. It never has to read the history.

## Lifecycle

```
Proposed ──accept──► Accepted ──close──► Closed      (docs/adr/closed/)
    │                    │
    └──────reject────────┴────────────► Rejected    (docs/adr/closed/)
any record ──supersede --by <m>──────► Superseded by ADR-<m>
```

1. **Propose** — `bash tools/harness/adr.sh new "<title>"`, before the code
   exists. Fill Context, Options considered (the chosen one and each rejected
   one with the reason it lost), the Decision in one sentence, Consequences
   including the accepted downside, Evidence. Set **Closes-when**: the
   observable condition that will make it closable.
2. **Accept** — a person accepts it (`adr.sh accept <n>`). An agent proposes; it
   does not accept its own structural decision.
3. **Implement** — the PRs cite `ADR-NNNN`.
4. **Close** — in the PR that completes the implementation:
   a. write the result where it will be read (see the table below), in the
      present tense, with `(ADR-NNNN)` beside it;
   b. `bash tools/harness/adr.sh close <n> --outcome <path> [--outcome <path>]`.
   The tool refuses to close a record whose outcome does not cite it.
5. **Change later** — never edit a closed record and never append an amendment.
   Open a new record; when it closes, the current-state text is rewritten and
   `adr.sh supersede <old> --by <new>` marks the old one.

## Where the result goes at close

Pick the strongest home that fits; a decision may have more than one.

| The decision is | Its home | Example |
|---|---|---|
| A constraint a machine can check | A test, lint rule, hook or CI check, with the ADR id in its comment | "only `net/client` opens sockets" as an import-boundary test |
| What the system is | `ARCHITECTURE.md` or the area document it links | the component table, a diagram, an invariant line |
| How work is done here | `docs/process/<rule>.md` or a line in `AGENTS.md` | "releases are cut from tags" |
| Fully expressed by the code | The code path itself, cited in a header comment | a chosen library behind one adapter |

Write the result as a fact about the system, not as a story: no "previously",
no "we changed", no dates. The story stays in the closed record.

## Budgets (checked by `adr.sh check`, run in CI)

- A record is at most 120 lines. A longer one is two decisions or a design
  document; put the design in `docs/` and keep the decision short.
- At most 7 records are open. More means decisions are being made faster than
  they are implemented: close or reject before opening another.
- An Accepted record open for more than 60 days is reported. Close it, reject
  it, or split off the part that is done.
- A closed record's outcome must still exist and still cite it. Deleting the
  statement a decision produced is itself a decision: supersede it.

## What a record is not

- Not a changelog: a record with no rejected option, no accepted downside and
  no evidence is a commit message.
- Not a task: work is tracked in issues (`issue-tracking.md`). An issue may
  track the implementation; the record carries the decision.
- Not documentation: nothing should need to read a closed record to operate,
  build or change the system.

## Before a PR that opens, accepts or closes a record

State the set in the PR body, one line each: `ADR-NNNN · title · status ·
decision` and, for a closed one, where its result now lives.

Decided by ADR-0001.
