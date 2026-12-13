# Fit gate — place the change before building it

Applies to every request to add a feature, fix a bug or write new code,
**before the first file is written**. A change that quietly departs from the
recorded design, or re-implements a job the project already has one mechanism
for, is a defect even when the code is correct.

## 1. Classify

Load enough to place the change: `ARCHITECTURE.md`, the open records in
`docs/adr/README.md` whose subject it touches, the `docs/process/` rule for the
area. Then classify it as exactly one of:

| Class | Meaning | Action |
|---|---|---|
| **FITS** | Implements or repairs an existing pattern as documented | Proceed; name the pattern |
| **EXTENDS** | Adds a new instance through an established extension point | Proceed under that area's checklist |
| **DEVIATES** | A new pattern, mechanism, dependency or boundary; a second implementation of an existing job; a contradiction of a recorded decision; or a fit that cannot be determined | **Stop and ask before writing anything** |

When unsure between EXTENDS and DEVIATES, choose DEVIATES. A question costs
minutes; an unagreed deviation costs an audit.

State the result in one line with the work:

> Fit check: **FITS** — repairs the retry wrapper described in
> `ARCHITECTURE.md` "Outbound calls"; no new pattern.

An unstated classification is a skipped gate.

## 2. Reuse first

Before writing a helper, script, service or mechanism, search for the existing
implementation of that job and be able to say what you searched. If one exists,
extend or call it and fix it in place. A second parallel implementation is
DEVIATES. The project lists its single-implementation anchors in
`ARCHITECTURE.md` ("One way to do it"); keep that list current.

## 3. The deviation question

A DEVIATES is a decision for a person, never delivered as a finished change.
The question contains:

1. What the canon says, cited (document and heading, or file and name).
2. What the request needs that the canon does not cover or contradicts.
3. Two or three options with a recommendation, including "extend the existing
   mechanism" where viable and "do not do it" where the request may be redundant.
4. What each option implies: a decision record, a breaking change, a new
   dependency, documents to update.

Asking and ending the turn is the deliverable for that turn. When the options
need more than one exchange to settle, offer the person the `grill` skill
instead of one long question. An approved deviation is normally a structural
decision: open the record first (`decision-records.md`).

## 4. What does not trigger a question

A routine fix inside an existing pattern, a documentation correction, a
dependency patch bump, content added through an extension point: state FITS or
EXTENDS and proceed. The gate catches deviation; it is not a permission prompt
on every task.

## 5. Drift found along the way

An already existing duplicate, a leftover from a superseded design or an
undocumented deviation is a finding (`issue-tracking.md`). Do not consolidate
on your own: retiring one of two mechanisms is a structural decision.
