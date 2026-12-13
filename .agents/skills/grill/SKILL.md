---
name: grill
description: Interview a person about a plan or design until both sides share one understanding of it — rounds of numbered questions, each with a recommended answer, asking only what the person must decide and finding out the rest from the repository; settled terms go into ARCHITECTURE.md and a structural decision into a proposed record. Start only when a person asks, or when the agent proposes it after a fit check comes back DEVIATES or unclear and the person agrees.
disable-model-invocation: true
---

# grill

Run when a person asks, or when the agent proposes it and the person agrees:
it spends the person's time. Rules it applies: `docs/process/fit-gate.md` (a
DEVIATES is the person's decision), `docs/process/evidence-based-claims.md`
(facts come from the repository, not from the person or from memory),
`docs/process/decision-records.md`.

What it prevents: work started on a plan that the person and the agent
understand differently, found out only at review.

## 1. Map the decisions

Read `ARCHITECTURE.md`, its "Terms" section, the open records the plan
touches and the code it would change. Write down the decisions the plan
needs, and which depend on which. A decision whose prerequisites are settled
is open now; the rest wait.

Split what you find into two kinds:

- **Facts** (what the code does, what a dependency supports, what a command
  prints): find them yourself, in the repository or by running something,
  and cite them. Never ask the person a fact you can look up.
- **Decisions** (what should happen, what matters more, what is out of
  scope): only the person makes these.

## 2. Ask in rounds

Each round asks every open decision at once, numbered, each with the answer
you recommend and why in one line:

```text
Q1. Should a failed import retry, or stop the run?
    Recommended: stop the run, because a retry hides a malformed file
    (the parser fails the same way every time).
Q2. ...
```

Word each question so that "yes" accepts the recommendation. Keep a round to
what can be answered without the next round's answers. After the answers,
recompute what is open and ask the next round.

When an answer contradicts the code, a recorded decision or an earlier answer,
say so with the evidence and ask again; do not pick a side for the person.

## 3. Keep the vocabulary

When a word is used in two meanings, or two words for one thing, settle it in
the round. Record a settled term in the "Terms" section of `ARCHITECTURE.md`
in the same change: the term, one sentence of meaning, and what it is not.
Terms describe the domain, not the implementation.

## 4. Finish

The interview ends when nothing is open, or when the person stops it. Then:

1. Summarise the agreed design in a short list: the decisions, the terms, what
   is out of scope. Ask the person to confirm it.
2. A structural decision gets a proposed record (`record-decision`); the
   person accepts it.
3. State the fit classification again, now with the answers.
4. Say the next step: build it, cut it into issues (`to-tickets`), or stop.

Nothing is built during the interview.
