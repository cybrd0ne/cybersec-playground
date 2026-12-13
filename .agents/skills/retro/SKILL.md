---
name: retro
description: Review the session just finished for what the working environment should change — each correction, repeated instruction, wrong assumption, refused or failed step and slow loop becomes a proposed check, rule line, skill change, document or tool fix, most severe first. Start only when a person asks, at the end of a session and before its context is cleared.
disable-model-invocation: true
---

# retro

Run only on a person's request, in the session it reviews: the evidence is in
this context and is gone once it is cleared. Rules it applies:
`docs/process/harness-maintenance.md` (where a rule goes, budgets, who
approves), working rule 10 in `AGENTS.md` (prefer a check to a sentence).

What it prevents: the same correction made by hand in every session because
nothing changed after the first.

## 1. Collect

Go through the session and list each event, with a short quote or the command
and its output:

- the person corrected a result, an approach or a claim;
- the person repeated an instruction already given;
- a guard, hook, check or permission refused a step, or a check failed;
- a claim was made and later found wrong;
- something was looked up more than once, or a loop was slow;
- a step was skipped, worked around or left unverified.

Leave out secrets, personal details and real hostnames
(`docs/process/neutral-authoring.md`).

## 2. Classify

| If the cause is | The change is |
|---|---|
| Mechanical: a script could have told | a check, test, hook or CI step whose failure says how to fix it |
| A judgement the agent got wrong | one line in the most specific rule file |
| A procedure followed badly or missing | a change to a skill, or a new one |
| Knowledge the agent could not find | a document, or "Project specifics" in `AGENTS.md` |
| Friction in a tool or permission | a tool or settings change |
| A one-off with no pattern | nothing; say so |

The bar (`harness-maintenance.md`): one occurrence is an anecdote. Propose a
change for a pattern (it happened before: search the issues and the project's
notes) or for one occurrence that was severe (a wrong result reached a pull
request, a secret came close to exposure, something irreversible nearly ran).

## 3. Propose

Most severe first:

| # | What happened (evidence) | Change: where and what | Kind | Severity | Who |
|---|---|---|---|---|---|

"Who": the agent can make it, or it needs a person (`AGENTS.md`, guards, CI
and hook configuration are "ask first").

## 4. Act on what is accepted

Ask which proposals to take. For each accepted one: make the change on a
branch through the normal flow, or open an issue when it is not for now
(`docs/process/issue-tracking.md`). A personal preference goes in the
person's own tool settings, not in the committed files. Nothing from §3 is
applied without the person's answer.
