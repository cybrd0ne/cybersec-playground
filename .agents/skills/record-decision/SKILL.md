---
name: record-decision
description: Propose a decision record (ADR) for a structural decision — a boundary, engine, protocol, contract, naming scheme, repository split or working-process rule — before the code exists. Use when a change is classified DEVIATES and was agreed, when a decision is made or reversed, or when a review finds a structural decision with no record. Creates a Proposed record under docs/adr/; a person accepts it.
---

# record-decision

Rule: `docs/process/decision-records.md`. A record is short, immutable and has
a lifetime: it will be closed when the decision is implemented.

## 1. Is a record warranted?

Yes, when "why is it this way?" cannot be answered from the code alone. No,
for a routine fix, a refactor with no interface change, a dependency bump, or
content added through an existing extension point. If nothing was rejected and
nothing was given up, it is a commit message, not a decision.

Check it is not already decided or open: `bash tools/harness/adr.sh list`, and
search `ARCHITECTURE.md` and `docs/adr/closed/README.md` for the subject. A
decision that changes an earlier one is a new record that will supersede it.

## 2. Gather before writing

Ask the person for whatever is missing. Do not invent it.

- **Context** — the force behind the decision, with evidence read this session.
- **Options** — the chosen one, each rejected one with the reason it lost, and
  what doing nothing costs.
- **Decision** — one sentence.
- **Consequences** — including the downside that is accepted.
- **Closes-when** — the observable condition that will make it closable. Prefer
  one a machine can check.
- **Home** — where the result will live once implemented: a check, a section of
  `ARCHITECTURE.md`, a rule in `docs/process/`.

## 3. Write

```bash
bash tools/harness/adr.sh new "<title: the decision as a statement>"
```

Fill the created file. Keep it under the 120-line budget; a design that needs
more goes into a document under `docs/`, linked from Evidence.

## 4. Finish

1. `bash tools/harness/adr.sh check`
2. Report the record: `ADR-NNNN · title · Proposed · the decision`, and what a
   person must do: accept it (`adr.sh accept <n>`) or reject it.
3. Do not accept your own record and do not start the implementation of a
   Proposed structural decision without that acceptance.

If the open budget is exceeded, say so and list the open records that look
closable instead of opening another.
