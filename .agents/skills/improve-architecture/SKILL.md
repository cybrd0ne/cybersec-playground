---
name: improve-architecture
description: Look for structure that makes one area of the code hard to change — shallow modules, interfaces that leak, changes that always touch many places, a second mechanism for one job, code no test can reach — and report each candidate with its evidence, ranked; then work through the one the person picks, ending in a decision record or issues, not code. Start only when a person asks, or on a schedule the person set up.
disable-model-invocation: true
---

# improve-architecture

Run only when a person asks, or on a schedule the person set up: it reads a
lot and proposes structural change. Rules it applies:
`docs/process/fit-gate.md` ("One way to do it" in `ARCHITECTURE.md`),
`docs/process/evidence-based-claims.md` (every candidate cites files and
commands), `docs/process/decision-records.md`,
`docs/process/issue-tracking.md`.

What it prevents: structure that slows every change, noticed only as
friction and never named, so nothing is done about it.

## 1. Pick the area

Use the area the person names. Without one, find where change concentrates:

```bash
git log --since=90.days --name-only --format= | sort | uniq -c | sort -rn | head -20
```

One area per run. Read `ARCHITECTURE.md`, its "Terms", and the open records
for that area first: a structure a record chose on purpose is not a finding
unless the friction is real and cited.

## 2. Look

Explore with fresh context (a separate agent when the tool has one). Look for:

| Signal | How to see it |
|---|---|
| A shallow module: its interface is about as complex as what it hides | Callers pass through most of its parameters; it mostly forwards |
| An interface that leaks | Callers depend on its internals, its order of calls or its error text |
| Changes that always touch many places | Files that change together in `git log` but live apart |
| A second mechanism for one job | Two ways to do something `ARCHITECTURE.md` lists once |
| Code no test can reach | No interface where a test can drive it without a live system |
| Dead or duplicated code | No caller; the same logic in two places |

## 3. Report

For each candidate, most valuable first:

| # | Where (paths) | Problem, with evidence | Direction of the fix | What it would make easier | Confidence |
|---|---|---|---|---|---|

Confidence is **strong** (cited friction, clear fix), **worth exploring**, or
**speculative**. Name the direction of a fix; do not design interfaces before
the person picks a candidate. End with the one you would do first and why.

## 4. Work through the chosen one

When the person picks a candidate:

1. Settle the design with the person, using `grill`.
2. State the fit classification. A new mechanism or boundary is DEVIATES:
   it gets a proposed record (`record-decision`) for the person to accept.
3. Cut the work into issues (`to-tickets`), or hand it to the delivery
   pipeline. A candidate not taken now becomes an issue if it clears the bar
   in `issue-tracking.md`.

A rejected candidate with a reason worth keeping is written into
`ARCHITECTURE.md` or a record, so the next run does not propose it again.
This skill changes no code itself.
