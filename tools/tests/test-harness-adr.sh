#!/usr/bin/env bash
#
# test-harness-adr.sh — the decision-record lifecycle (tools/harness/adr.sh)
# and the adapter and budget checks (sync.sh, check.sh), on a copy of the
# harness in a temp directory. No network.
# Run: bash tools/tests/test-harness-adr.sh

set -euo pipefail
IFS=$'\n\t'

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd -- "${HERE}/../.." && pwd -P)"
# shellcheck source=tools/harness/testlib.sh
source "${HERE}/../harness/testlib.sh"

T="$(mktemp -d)"
trap 'rm -rf -- "$T"' EXIT
W="${T}/w"
mkdir -p "${W}/docs/adr/closed" "${W}/tools"
cp -R "${ROOT}/tools/harness" "${W}/tools/harness"
# The tests below exercise every tool, whichever ones this repository uses.
rm -f "${W}/tools/harness/tools.conf"
cp "${ROOT}/docs/adr/README.md" "${ROOT}/docs/adr/TEMPLATE.md" "${W}/docs/adr/"
cp "${ROOT}/docs/adr/closed/README.md" "${W}/docs/adr/closed/README.md"
# An empty archive: drop the rows the shipped index carries.
adr() { ADR_TODAY="${TODAY:-2030-01-10}" bash "${W}/tools/harness/adr.sh" "$@"; }
adr index
printf '# Architecture\n' > "${W}/ARCHITECTURE.md"

OUT="" RC=0
try() { RC=0; OUT="$("$@" 2>&1)" || RC=$?; }

# fill <file> <closes-when>: a complete record from the template.
fill() {
  awk -v c="$2" '/^- Closes-when:/ { print "- Closes-when: " c; next } { print }' "$1" > "${T}/f"
  cat "${T}/f" > "$1"
}

echo "== new, numbering, index"
try adr new "Use one HTTP client"
assert_eq "new exits 0" 0 "$RC"
assert_eq "new prints the path" "docs/adr/0001-use-one-http-client.md" "$OUT"
r1="${W}/docs/adr/0001-use-one-http-client.md"
assert_eq "title rendered" "# ADR-0001 — Use one HTTP client" "$(sed -n 1p "$r1")"
assert_eq "date rendered" "- Date: 2030-01-10" "$(grep '^- Date:' "$r1")"
assert_eq "next number" "0002" "$(adr next)"
try grep -c '0001-use-one-http-client.md' "${W}/docs/adr/README.md"
assert_eq "open index lists it" 1 "$OUT"
try adr new "bad | title"
assert_eq "a title with a pipe is refused" 1 "$RC"

echo "== accept needs a closing condition"
try adr accept 1
assert_eq "accept refuses the template placeholder" 1 "$RC"
fill "$r1" "the build fails on a second client"
try adr accept 1
assert_eq "accept exits 0" 0 "$RC"
assert_eq "status Accepted" "- Status: Accepted" "$(grep '^- Status:' "$r1")"
try adr check
assert_eq "check passes with one accepted record" 0 "$RC"

echo "== close needs a home that cites the record"
try adr close 1
assert_eq "close without --outcome is refused" 1 "$RC"
try adr close 1 --outcome nope.md
assert_eq "close with a missing outcome is refused" 1 "$RC"
try adr close 1 --outcome ARCHITECTURE.md
assert_eq "close with an outcome that does not cite it is refused" 1 "$RC"
assert_eq "the record did not move" yes "$([[ -f "$r1" ]] && echo yes || echo no)"
printf -- '- Only `net/client` opens sockets (ADR-0001).\n' >> "${W}/ARCHITECTURE.md"
try adr close 1 --outcome ARCHITECTURE.md
assert_eq "close exits 0" 0 "$RC"
c1="${W}/docs/adr/closed/0001-use-one-http-client.md"
assert_eq "the record is archived" yes "$([[ -f "$c1" && ! -f "$r1" ]] && echo yes || echo no)"
assert_eq "status Closed" "- Status: Closed" "$(grep '^- Status:' "$c1")"
assert_eq "closed date" "- Closed: 2030-01-10" "$(grep '^- Closed:' "$c1")"
assert_eq "outcome recorded" "- Outcome: ARCHITECTURE.md" "$(grep '^- Outcome:' "$c1")"
try grep -c '0001-use-one-http-client.md' "${W}/docs/adr/README.md"
assert_eq "gone from the open index" 0 "$OUT"
try grep -c '0001-use-one-http-client.md' "${W}/docs/adr/closed/README.md"
assert_eq "listed in the closed index" 1 "$OUT"
try adr check
assert_eq "check passes after close" 0 "$RC"
try adr close 1 --outcome ARCHITECTURE.md
assert_eq "closing twice is refused" 1 "$RC"

echo "== a closed decision keeps its home"
cp "${W}/ARCHITECTURE.md" "${T}/arch"
printf '# Architecture\n' > "${W}/ARCHITECTURE.md"
try adr check
assert_eq "check fails when the outcome no longer cites the record" 1 "$RC"
cp "${T}/arch" "${W}/ARCHITECTURE.md"

echo "== records are never amended"
printf '\n## Amendment 2030-02-01\n\nChanged.\n' >> "$c1"
try adr check
assert_eq "an amendment section fails the check" 1 "$RC"
sed -e '/^## Amendment/,$d' "$c1" > "${T}/f" && cat "${T}/f" > "$c1"
try adr check
assert_eq "check passes again" 0 "$RC"

echo "== reject and supersede"
adr new "Cache responses on disk" >/dev/null
try adr reject 2
assert_eq "reject without a reason is refused" 1 "$RC"
try adr reject 2 --reason "memory cache is enough"
assert_eq "reject exits 0" 0 "$RC"
assert_eq "rejected record archived" "- Status: Rejected" "$(grep '^- Status:' "${W}/docs/adr/closed/0002-cache-responses-on-disk.md")"
adr new "Use two HTTP clients" >/dev/null
try adr supersede 1 --by 3
assert_eq "supersede exits 0" 0 "$RC"
assert_eq "old record marked" "- Status: Superseded by ADR-0003" "$(grep '^- Status:' "$c1")"
try adr supersede 3 --by 3
assert_eq "a record does not supersede itself" 1 "$RC"
try adr check
assert_eq "check passes with closed, rejected and superseded records" 0 "$RC"
assert_eq "numbers are never reused" "0004" "$(adr next)"

echo "== budgets"
r3="${W}/docs/adr/0003-use-two-http-clients.md"
fill "$r3" "both clients are behind one interface"
adr accept 3
TODAY=2030-06-01 try adr check
assert_eq "a stale accepted record is a warning" 0 "$RC"
assert_eq "the warning names it" yes "$([[ "$OUT" == *"ADR-0003: Accepted"*"still open"* ]] && echo yes || echo no)"
TODAY=2030-06-01 try adr check --strict
assert_eq "--strict fails on the warning" 1 "$RC"
cp "$r3" "${T}/r3"
i=0; while ((i < 130)); do echo "filler" >> "$r3"; i=$((i + 1)); done
try adr check
assert_eq "a record over the line budget fails" 1 "$RC"
cp "${T}/r3" "$r3"
ADR_MAX_OPEN=0 try adr check --strict
assert_eq "too many open records is a warning" 1 "$RC"

echo "== structure"
cp "$r3" "${T}/r3"
grep -v '^## Consequences$' "${T}/r3" > "$r3"
try adr check
assert_eq "a missing section fails" 1 "$RC"
cp "${T}/r3" "$r3"
cp "$r3" "${W}/docs/adr/0003-duplicate.md"
try adr check
assert_eq "a duplicate number fails" 1 "$RC"
rm "${W}/docs/adr/0003-duplicate.md"
printf '\nstray\n' >> "${W}/docs/adr/README.md"
adr index
sed -e 's/| Accepted |/| Proposed |/' "${W}/docs/adr/README.md" > "${T}/f" && cat "${T}/f" > "${W}/docs/adr/README.md"
try adr check
assert_eq "a hand-edited index fails" 1 "$RC"
adr index
try adr check
assert_eq "index regenerates" 0 "$RC"

echo "== sync: skill pointers and role adapters"
mkdir -p "${W}/.agents/skills/demo-skill" "${W}/.agents/roles"
printf -- '---\nname: demo-skill\ndescription: A demo. Use for tests.\n---\n\n# demo\n' > "${W}/.agents/skills/demo-skill/SKILL.md"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "a missing pointer fails the check" 1 "$RC"
try bash "${W}/tools/harness/sync.sh"
assert_eq "sync writes" 0 "$RC"
p="${W}/.claude/skills/demo-skill/SKILL.md"
assert_eq "pointer carries the name" "name: demo-skill" "$(sed -n 2p "$p")"
assert_eq "pointer carries the description" "description: A demo. Use for tests." "$(sed -n 3p "$p")"
assert_eq "pointer names the source" yes "$(grep -q '.agents/skills/demo-skill/SKILL.md' "$p" && echo yes || echo no)"
assert_eq "a skill the agent may start has no manual flag" no "$(grep -q '^disable-model-invocation:' "$p" && echo yes || echo no)"
mkdir -p "${W}/.agents/skills/demo-manual"
printf -- '---\nname: demo-manual\ndescription: Only when a person asks.\ndisable-model-invocation: true\n---\n\n# demo\n' > "${W}/.agents/skills/demo-manual/SKILL.md"
try bash "${W}/tools/harness/sync.sh"
assert_eq "the manual flag reaches the claude pointer" "disable-model-invocation: true" "$(sed -n 4p "${W}/.claude/skills/demo-manual/SKILL.md")"
printf -- '---\nname: demo-manual\ndescription: Only when a person asks.\ndisable-model-invocation: maybe\n---\n\n# demo\n' > "${W}/.agents/skills/demo-manual/SKILL.md"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "a manual flag other than true or false fails" 1 "$RC"
rm -rf "${W}/.agents/skills/demo-manual" "${W}/.claude/skills/demo-manual"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "check passes after sync" 0 "$RC"
sed -e 's/A demo\./Changed./' "${W}/.agents/skills/demo-skill/SKILL.md" > "${T}/f" && cat "${T}/f" > "${W}/.agents/skills/demo-skill/SKILL.md"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "a stale pointer fails the check" 1 "$RC"
sed -e 's/^name: demo-skill/name: other/' "${W}/.agents/skills/demo-skill/SKILL.md" > "${T}/f" && cat "${T}/f" > "${W}/.agents/skills/demo-skill/SKILL.md"
try bash "${W}/tools/harness/sync.sh"
assert_eq "a name that differs from the folder fails" 1 "$RC"
rm -rf "${W}/.agents/skills/demo-skill"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "an orphan pointer fails the check" 1 "$RC"
bash "${W}/tools/harness/sync.sh" >/dev/null
assert_eq "sync removes the orphan" no "$([[ -e "${W}/.claude/skills/demo-skill" ]] && echo yes || echo no)"
printf -- '---\ndescription: A demo role.\nclaude-tools: Read, Grep\n---\n\n# Role: demo\n' > "${W}/.agents/roles/demo.md"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "a role without adapters fails the check" 1 "$RC"
bash "${W}/tools/harness/sync.sh" >/dev/null
assert_eq "claude adapter carries the tools" "tools: Read, Grep" "$(sed -n 4p "${W}/.claude/agents/demo.md")"
assert_eq "copilot adapter points to the role" yes "$(grep -q '.agents/roles/demo.md' "${W}/.github/agents/demo.agent.md" && echo yes || echo no)"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "generated role adapters pass" 0 "$RC"
printf 'Also do this extra thing.\n' >> "${W}/.claude/agents/demo.md"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "an adapter edited by hand fails the check" 1 "$RC"
bash "${W}/tools/harness/sync.sh" >/dev/null
try grep -c 'extra thing' "${W}/.claude/agents/demo.md"
assert_eq "sync restores the adapter from its source" 0 "$OUT"

echo "== scoped rules reach each tool in its own format"
mkdir -p "${W}/docs/process/scoped"
printf -- '---\ndescription: Demo rule.\nglobs: "**/*.demo, conf/*.x"\n---\n\n- Do the thing.\n' > "${W}/docs/process/scoped/demo.md"
bash "${W}/tools/harness/sync.sh" >/dev/null
assert_eq "claude: a list of paths" '  - "**/*.demo"' "$(sed -n 3p "${W}/.claude/rules/demo.md")"
assert_eq "copilot: applyTo" 'applyTo: "**/*.demo,conf/*.x"' "$(sed -n 2p "${W}/.github/instructions/demo.instructions.md")"
assert_eq "antigravity: glob trigger" 'globs: "**/*.demo, conf/*.x"' "$(sed -n 3p "${W}/.agents/rules/demo.md")"
assert_eq "the same body everywhere" 3 "$(grep -l -- '- Do the thing.' "${W}/.claude/rules/demo.md" "${W}/.github/instructions/demo.instructions.md" "${W}/.agents/rules/demo.md" | wc -l | tr -d ' ')"

echo "== tools: one tool, the others cleaned up"
printf '@AGENTS.md\n' > "${W}/CLAUDE.md"
mkdir -p "${W}/.claude/hooks" "${W}/.github/hooks"
printf '{"hooks": "tools/harness/guard.sh"}\n' > "${W}/.claude/settings.json"
printf '{"hooks": "tools/harness/guard.sh"}\n' > "${W}/.github/hooks/harness.json"
printf '{"hooks": "tools/harness/guard.sh"}\n' > "${W}/.agents/hooks.json"
printf '# my own notes\n' > "${W}/.claude/rules/own.md"
tl() { bash "${W}/tools/harness/tools.sh" "$@"; }
assert_eq "all tools by default" "tools: claude copilot antigravity" "$(tl show)"
try tl set copilot --dry-run
assert_eq "--dry-run changes nothing" yes "$([[ -f "${W}/CLAUDE.md" && ! -f "${W}/tools/harness/tools.conf" ]] && echo yes || echo no)"
try tl set nope
assert_eq "an unknown tool is refused" 2 "$RC"
try tl set copilot
assert_eq "set exits 0" 0 "$RC"
assert_eq "show reports the choice" "tools: copilot" "$(tl show)"
for f in CLAUDE.md .claude/settings.json .claude/agents/demo.md .claude/rules/demo.md .agents/hooks.json .agents/rules/demo.md; do
  assert_eq "removed: ${f}" no "$([[ -e "${W}/${f}" ]] && echo yes || echo no)"
done
for f in .github/hooks/harness.json .github/agents/demo.agent.md .github/instructions/demo.instructions.md .agents/roles/demo.md docs/process/scoped/demo.md; do
  assert_eq "kept: ${f}" yes "$([[ -e "${W}/${f}" ]] && echo yes || echo no)"
done
assert_eq "a hand-written file of a removed tool is left alone" yes "$([[ -f "${W}/.claude/rules/own.md" ]] && echo yes || echo no)"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "check passes for the chosen tool" 0 "$RC"
mkdir -p "${W}/.agents/rules" && cp "${W}/.github/instructions/demo.instructions.md" "${W}/.agents/rules/demo.md"
try bash "${W}/tools/harness/sync.sh" --check
assert_eq "a generated file of a tool not in use fails the check" 1 "$RC"
bash "${W}/tools/harness/sync.sh" >/dev/null
assert_eq "sync removes it" no "$([[ -e "${W}/.agents/rules/demo.md" ]] && echo yes || echo no)"
tl set all >/dev/null
assert_eq "all restores the generated adapters" yes "$([[ -f "${W}/.claude/rules/demo.md" && -f "${W}/.agents/rules/demo.md" ]] && echo yes || echo no)"
rm -f "${W}/docs/process/scoped/demo.md" "${W}/.agents/roles/demo.md"
bash "${W}/tools/harness/sync.sh" >/dev/null

echo "== check: AGENTS.md budget, rule index, named paths"
mkdir -p "${W}/docs/process"
printf '# Rule\n' > "${W}/docs/process/a-rule.md"
printf '# Agents\n\nRead `docs/process/a-rule.md`.\n' > "${W}/AGENTS.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "check passes on a consistent tree" 0 "$RC"
printf '# Rule\n' > "${W}/docs/process/orphan.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "a rule not indexed in AGENTS.md fails" 1 "$RC"
rm "${W}/docs/process/orphan.md"
printf 'See `docs/process/gone.md`.\n' >> "${W}/docs/process/a-rule.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "a named path that does not exist fails" 1 "$RC"
printf '# Rule\n\nSee `docs/process/<name>.md`.\n' > "${W}/docs/process/a-rule.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "a placeholder path is not checked" 0 "$RC"
printf '@AGENTS.md\n\n<!-- a comment is fine -->\n' > "${W}/CLAUDE.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "CLAUDE.md as a pure import passes" 0 "$RC"
printf '@AGENTS.md\n\nAlways use tabs.\n' > "${W}/CLAUDE.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "a rule written into CLAUDE.md fails" 1 "$RC"
printf 'Always use tabs.\n' > "${W}/CLAUDE.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "CLAUDE.md without the import fails" 1 "$RC"
rm "${W}/CLAUDE.md"
printf 'Use tabs.\n' > "${W}/GEMINI.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "a second instruction file for another tool fails" 1 "$RC"
rm "${W}/GEMINI.md"
HARNESS_AGENTS_MAX_LINES=2 try bash "${W}/tools/harness/check.sh"
assert_eq "AGENTS.md over its budget fails" 1 "$RC"
mv "${W}/AGENTS.md" "${T}/AGENTS.md"
try bash "${W}/tools/harness/check.sh"
assert_eq "a missing AGENTS.md fails" 1 "$RC"

test_summary
