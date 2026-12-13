# Documents change with the code

A change to behaviour is not complete until the documents that describe the
affected area say the new truth, **in the same PR**.

## 1. What obliges an update

| Change | Update |
|---|---|
| Component added, removed or moved; a flow or boundary changed | `ARCHITECTURE.md` and its diagram, in code (Mermaid) |
| New or changed command, script, workflow step | The document or README that tells a person when and how to run it; "Commands" in `AGENTS.md` if agents run it |
| New configuration key or environment variable | The example file with a comment, and the reference that lists them |
| Changed public contract (API, schema, file format, CLI) | Its specification, and `BREAKING CHANGE:` in the commit when it breaks |
| A structural decision implemented | Close its record (`decision-records.md`) |
| A new working rule, or a rule that no longer matches practice | `docs/process/`, and the one line in `AGENTS.md` |
| A skill's procedure changed | The skill's `SKILL.md` |
| File or directory renamed | Every path that names it: `AGENTS.md`, rules, skills, hook configuration |

## 2. How to write the update

- Current state, present tense. Replace the old text; do not append a note
  beside it (`neutral-authoring.md` §3).
- One home per fact. Link to it from elsewhere instead of repeating it: two
  copies drift, and an agent that reads the stale one acts on it.
- Diagrams are code. A session that changes a flow changes the diagram in the
  same PR; a stale diagram is a bug.
- A fact the session learned the hard way (an ordering constraint, a naming
  trap) goes into the document or rule where the next session will meet it.
  Tool memory is private to one person and one tool.

## 3. Garbage collection

Text that is no longer true costs more than missing text: agents follow it.

- Delete a document section when the thing it describes is deleted.
- A stub, `TODO` or "coming soon" in a document carries an issue number or is
  removed.
- Stale text found while working on something else is a finding
  (`issue-tracking.md`); fix it now when the change already touches the file.
- The periodic sweep is the `harness-review` skill.

## 4. Before marking a PR ready

- [ ] Documents updated for every changed behaviour, command and key
- [ ] `ARCHITECTURE.md` and its diagram current
- [ ] Records opened, accepted or closed are listed in the PR body
- [ ] No unlinked stub or `TODO` in documents
- [ ] `bash tools/harness/check.sh` passes
