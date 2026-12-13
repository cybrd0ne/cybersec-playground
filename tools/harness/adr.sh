#!/usr/bin/env bash
#
# adr.sh — decision records with a closing lifecycle (docs/process/decision-records.md).
#
# A record is opened when a structural decision is proposed and CLOSED when the
# decision is implemented: its durable outcome is first written into the
# current-state documents (or a check that enforces it), then the record moves
# to docs/adr/closed/, which agents do not load by default. Open records are
# the only ones a session has to read.
#
# Usage: tools/harness/adr.sh <command>
#   new "<title>"                       create docs/adr/NNNN-<slug>.md (Proposed)
#   accept <n>                          Proposed -> Accepted
#   close <n> --outcome <path> [...]    Accepted -> Closed; each <path> must exist
#                                       and one of them must cite ADR-NNNN
#   reject <n> --reason "<text>"        Proposed|Accepted -> Rejected (archived)
#   supersede <n> --by <m>              mark <n> Superseded by ADR-<m> (archived)
#   index                               regenerate the tables in docs/adr/README.md
#                                       and docs/adr/closed/README.md
#   list                                open records, one line each
#   check [--strict]                    structure, numbering, budgets, outcomes,
#                                       index freshness; --strict fails on warnings
#   next                                the next free number
#
# Budgets (environment): ADR_MAX_LINES (120) lines per record, ADR_MAX_OPEN (7)
# open records, ADR_STALE_DAYS (60) days an Accepted record may stay open.

set -euo pipefail
IFS=$'\n\t'

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
adr_dir="${ADR_DIR:-${root}/docs/adr}"
closed_dir="${adr_dir}/closed"
max_lines="${ADR_MAX_LINES:-120}"
max_open="${ADR_MAX_OPEN:-7}"
stale_days="${ADR_STALE_DAYS:-60}"
today="${ADR_TODAY:-$(date +%Y-%m-%d)}"

die() { printf 'adr: %s\n' "$*" >&2; exit 1; }
note() { printf '%s\n' "$*" >&2; }

# Record files only: NNNN-<slug>.md.
records_in() {
  [[ -d "$1" ]] || return 0
  find "$1" -maxdepth 1 -type f -name '[0-9][0-9][0-9][0-9]-*.md' | sort
}

# field <file> <name>: the value of a "- Name: value" header line.
field() {
  sed -n "s/^- $2:[[:space:]]*//p" "$1" | head -1
}

# set_field <file> <name> <value>: replace the header line, or add it after Date.
set_field() {
  local f="$1" name="$2" value="$3" tmp
  tmp="$(mktemp)"
  if grep -q "^- ${name}:" "$f"; then
    awk -v n="- ${name}:" -v v="$value" '
      index($0, n) == 1 && !done { print n " " v; done = 1; next } { print }' "$f" > "$tmp"
  else
    awk -v n="- ${name}:" -v v="$value" '
      { print } /^- Date:/ && !done { print n " " v; done = 1 }' "$f" > "$tmp"
  fi
  cat -- "$tmp" > "$f"
  rm -f -- "$tmp"
}

num_of() { basename -- "$1" | cut -c1-4; }
title_of() { sed -n '1s/^# ADR-[0-9]\{4\} — //p' "$1"; }

# find_record <n>: path of record n, open or closed.
find_record() {
  local n f
  n="$(printf '%04d' "$((10#$1))")"
  for f in "${adr_dir}/${n}"-*.md "${closed_dir}/${n}"-*.md; do
    [[ -f "$f" ]] && { printf '%s\n' "$f"; return 0; }
  done
  die "no record ADR-${n}"
}

# The highest number in the working tree and, when the remote default branch
# is known, on it too: a number claimed by a merged branch is never reused.
next_number() {
  local max=0 n f ref
  while IFS= read -r f; do
    n="$((10#$(num_of "$f")))"
    ((n > max)) && max="$n"
  done < <(records_in "${adr_dir}"; records_in "${closed_dir}")
  ref="$(git -C "${root}" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "${ref}" ]]; then
    while IFS= read -r f; do
      [[ "$(basename -- "$f")" =~ ^([0-9]{4})-.*\.md$ ]] || continue
      n="$((10#${BASH_REMATCH[1]}))"
      ((n > max)) && max="$n"
    done < <(git -C "${root}" ls-tree -r --name-only "${ref}" -- docs/adr 2>/dev/null || true)
  fi
  printf '%04d\n' "$((max + 1))"
}

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\{1,\}/-/g' -e 's/^-//' -e 's/-$//' | cut -c1-60
}

# move <src> <dst>: git mv for a tracked file, mv otherwise.
move() {
  mkdir -p -- "$(dirname -- "$2")"
  if git -C "${root}" ls-files --error-unmatch -- "$1" >/dev/null 2>&1; then
    git -C "${root}" mv -- "$1" "$2"
  else
    mv -- "$1" "$2"
  fi
}

# --- index ------------------------------------------------------------------

open_table() {
  local f
  printf '| ADR | Title | Status | Date | Closes when |\n|---|---|---|---|---|\n'
  while IFS= read -r f; do
    printf '| [%s](%s) | %s | %s | %s | %s |\n' "$(num_of "$f")" "$(basename -- "$f")" \
      "$(title_of "$f")" "$(field "$f" Status)" "$(field "$f" Date)" "$(field "$f" Closes-when)"
  done < <(records_in "${adr_dir}")
}

closed_table() {
  local f
  printf '| ADR | Title | Status | Closed | Outcome |\n|---|---|---|---|---|\n'
  while IFS= read -r f; do
    printf '| [%s](%s) | %s | %s | %s | %s |\n' "$(num_of "$f")" "$(basename -- "$f")" \
      "$(title_of "$f")" "$(field "$f" Status)" "$(field "$f" Closed)" "$(field "$f" Outcome)"
  done < <(records_in "${closed_dir}")
}

# render_index <file> <table-function>: the file with the text between the
# index markers replaced by the table.
render_index() {
  local table
  table="$(mktemp)"
  "$2" > "$table"
  awk -v table="$table" '
    /<!-- adr-index:start -->/ {
      print
      while ((getline line < table) > 0) print line
      skip = 1
      next
    }
    /<!-- adr-index:end -->/ { skip = 0 }
    !skip { print }' "$1"
  rm -f -- "$table"
}
cmd_index() {
  local f tmp
  for f in "${adr_dir}/README.md:open_table" "${closed_dir}/README.md:closed_table"; do
    [[ -f "${f%%:*}" ]] || die "missing ${f%%:*}"
    grep -q '<!-- adr-index:start -->' "${f%%:*}" || die "no index markers in ${f%%:*}"
    tmp="$(mktemp)"
    render_index "${f%%:*}" "${f##*:}" > "$tmp"
    cat -- "$tmp" > "${f%%:*}"
    rm -f -- "$tmp"
  done
}

# --- commands ---------------------------------------------------------------

cmd_new() {
  local title="${1:-}" n slug f
  [[ -n "$title" ]] || die 'new needs a title: adr.sh new "<title>"'
  [[ "$title" != *$'\n'* && "$title" != *'|'* ]] || die "the title is one line without |"
  [[ -f "${adr_dir}/TEMPLATE.md" ]] || die "missing ${adr_dir}/TEMPLATE.md"
  n="$(next_number)"
  slug="$(slugify "$title")"
  [[ -n "$slug" ]] || die "the title gives an empty file name"
  f="${adr_dir}/${n}-${slug}.md"
  awk -v n="$n" -v t="$title" -v d="$today" '
    NR == 1 { print "# ADR-" n " — " t; next }
    /^- Date:/ { print "- Date: " d; next }
    { print }' "${adr_dir}/TEMPLATE.md" > "$f"
  cmd_index
  printf '%s\n' "${f#"${root}/"}"
}

cmd_accept() {
  local f
  f="$(find_record "${1:?accept needs a number}")"
  [[ "$(field "$f" Status)" == "Proposed" ]] || die "ADR-$(num_of "$f") is not Proposed"
  case "$(field "$f" Closes-when)" in
    "" | "<"*) die "ADR-$(num_of "$f") has no Closes-when condition: say what will make it closable" ;;
  esac
  set_field "$f" Status Accepted
  cmd_index
}

cmd_close() {
  local n="${1:?close needs a number}" f id cited="false" o
  local outcomes=()
  shift
  while (($#)); do
    case "$1" in
      --outcome) outcomes+=("${2:?--outcome needs a path}"); shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  f="$(find_record "$n")"
  id="ADR-$(num_of "$f")"
  [[ "$(dirname -- "$f")" == "${adr_dir}" ]] || die "${id} is already archived"
  [[ "$(field "$f" Status)" == "Accepted" ]] || die "${id} is not Accepted; only an accepted decision is closed"
  ((${#outcomes[@]})) || die "close needs --outcome <path>: where the durable result now lives"
  for o in "${outcomes[@]}"; do
    [[ -e "${root}/${o}" ]] || die "outcome does not exist: ${o}"
    [[ "$o" != docs/adr/* ]] || die "an outcome is never another record: ${o}"
    if [[ -f "${root}/${o}" ]] && grep -q -- "${id}" "${root}/${o}"; then cited="true"; fi
  done
  [[ "$cited" == "true" ]] || die "no outcome cites ${id}: write the result into the current-state document or check first, with (${id})"
  set_field "$f" Status Closed
  set_field "$f" Closed "$today"
  o="$(IFS=,; printf '%s' "${outcomes[*]}")"
  set_field "$f" Outcome "${o//,/, }"
  move "$f" "${closed_dir}/$(basename -- "$f")"
  cmd_index
  note "closed ${id} -> docs/adr/closed/$(basename -- "$f")"
}

cmd_reject() {
  local n="${1:?reject needs a number}" reason="" f
  shift
  while (($#)); do
    case "$1" in
      --reason) reason="${2:?--reason needs text}"; shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ -n "$reason" && "$reason" != *$'\n'* ]] || die "reject needs --reason \"<one line>\""
  f="$(find_record "$n")"
  [[ "$(dirname -- "$f")" == "${adr_dir}" ]] || die "ADR-$(num_of "$f") is already archived"
  set_field "$f" Status Rejected
  set_field "$f" Closed "$today"
  set_field "$f" Outcome "none — ${reason}"
  move "$f" "${closed_dir}/$(basename -- "$f")"
  cmd_index
}

cmd_supersede() {
  local n="${1:?supersede needs a number}" by="" f g
  shift
  while (($#)); do
    case "$1" in
      --by) by="${2:?--by needs a number}"; shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ -n "$by" ]] || die "supersede needs --by <number>"
  f="$(find_record "$n")"
  g="$(find_record "$by")"
  [[ "$f" != "$g" ]] || die "a record does not supersede itself"
  set_field "$f" Status "Superseded by ADR-$(num_of "$g")"
  [[ -n "$(field "$f" Closed)" ]] || set_field "$f" Closed "$today"
  if [[ "$(dirname -- "$f")" == "${adr_dir}" ]]; then
    move "$f" "${closed_dir}/$(basename -- "$f")"
  fi
  cmd_index
}

cmd_list() {
  local f
  while IFS= read -r f; do
    printf 'ADR-%s  %-9s %s  %s\n' "$(num_of "$f")" "$(field "$f" Status)" "$(field "$f" Date)" "$(title_of "$f")"
  done < <(records_in "${adr_dir}")
}

# days_between <YYYY-MM-DD> <YYYY-MM-DD>: whole days from the first to the second.
days_between() {
  local a b
  if date -j -f %Y-%m-%d "$1" +%s >/dev/null 2>&1; then
    a="$(date -j -f %Y-%m-%d "$1" +%s)"; b="$(date -j -f %Y-%m-%d "$2" +%s)"
  else
    a="$(date -d "$1" +%s)"; b="$(date -d "$2" +%s)"
  fi
  printf '%s\n' "$(((b - a) / 86400))"
}

cmd_check() {
  local strict="false" errors=0 warnings=0 f n id status where lines s o seen="" open=0 ok age target
  [[ "${1:-}" == "--strict" ]] && strict="true"
  err() { printf 'adr: FAIL %s\n' "$*" >&2; errors=$((errors + 1)); }
  warn() { printf 'adr: warn %s\n' "$*" >&2; warnings=$((warnings + 1)); }

  [[ -f "${adr_dir}/README.md" && -f "${closed_dir}/README.md" && -f "${adr_dir}/TEMPLATE.md" ]] \
    || die "docs/adr needs README.md, TEMPLATE.md and closed/README.md"

  while IFS= read -r f; do
    n="$(num_of "$f")"; id="ADR-${n}"
    where="open"; [[ "$(dirname -- "$f")" == "${closed_dir}" ]] && where="closed"
    case " ${seen} " in *" ${n} "*) err "${id}: number used twice" ;; esac
    seen="${seen} ${n}"
    [[ "$(sed -n 1p "$f")" == "# ${id} — "?* ]] || err "${id}: first line is not '# ${id} — <title>'"
    status="$(field "$f" Status)"
    [[ "$(field "$f" Date)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || err "${id}: Date is not YYYY-MM-DD"
    for s in Context "Options considered" Decision Consequences Evidence; do
      grep -q "^## ${s}\$" "$f" || err "${id}: section '## ${s}' missing"
    done
    if grep -qiE '^#{1,6}[[:space:]]+(amendment|update|addendum|history)' "$f"; then
      err "${id}: a record is never amended in place; open a new record that supersedes it"
    fi
    lines="$(wc -l < "$f" | tr -d ' ')"
    ((lines <= max_lines)) || err "${id}: ${lines} lines, over the budget of ${max_lines}"
    case "${where}:${status}" in
      open:Proposed) open=$((open + 1)) ;;
      open:Accepted)
        open=$((open + 1))
        case "$(field "$f" Closes-when)" in
          "" | "<"*) err "${id}: Accepted without a Closes-when condition" ;;
        esac
        if [[ "$(field "$f" Date)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
          age="$(days_between "$(field "$f" Date)" "$today")"
          ((age <= stale_days)) || warn "${id}: Accepted ${age} days ago and still open — close it, reject it, or re-date it with a reason"
        fi
        ;;
      closed:Closed)
        [[ "$(field "$f" Closed)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || err "${id}: Closed date missing"
        ok="false"
        while IFS= read -r o; do
          [[ -n "$o" ]] || continue
          if [[ ! -e "${root}/${o}" ]]; then err "${id}: outcome no longer exists: ${o}"; continue; fi
          if [[ -f "${root}/${o}" ]] && grep -q -- "${id}" "${root}/${o}"; then ok="true"; fi
        done < <(field "$f" Outcome | tr ',' '\n' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        [[ "$ok" == "true" ]] || err "${id}: no outcome cites ${id}; the decision has no home in the current state"
        ;;
      closed:Rejected)
        [[ -n "$(field "$f" Outcome)" ]] || err "${id}: Rejected without a reason in Outcome"
        ;;
      closed:Superseded\ by\ ADR-[0-9][0-9][0-9][0-9])
        target="${status##*ADR-}"
        ok="false"
        for o in "${adr_dir}/${target}"-*.md "${closed_dir}/${target}"-*.md; do
          [[ -f "$o" ]] && ok="true"
        done
        [[ "$ok" == "true" ]] || err "${id}: superseded by ADR-${target}, which does not exist"
        ;;
      *) err "${id}: status '${status}' is not valid in docs/adr/$([[ "$where" == closed ]] && printf 'closed/')" ;;
    esac
  done < <(records_in "${adr_dir}"; records_in "${closed_dir}")

  ((open <= max_open)) || warn "${open} open records, over the budget of ${max_open}: close or reject before opening more"

  for s in "${adr_dir}/README.md:open_table" "${closed_dir}/README.md:closed_table"; do
    if ! render_index "${s%%:*}" "${s##*:}" | cmp -s - "${s%%:*}"; then
      err "index out of date: ${s%%:*} (run tools/harness/adr.sh index)"
    fi
  done

  if ((errors)) || { [[ "$strict" == "true" ]] && ((warnings)); }; then
    die "${errors} error(s), ${warnings} warning(s)"
  fi
  printf 'adr: %d open, %d record(s) checked, %d warning(s)\n' "$open" "$(printf '%s' "$seen" | wc -w | tr -d ' ')" "$warnings"
}

command="${1:-}"
(($#)) && shift
case "${command}" in
  new) cmd_new "$@" ;;
  accept) cmd_accept "$@" ;;
  close) cmd_close "$@" ;;
  reject) cmd_reject "$@" ;;
  supersede) cmd_supersede "$@" ;;
  index) cmd_index ;;
  list) cmd_list ;;
  check) cmd_check "$@" ;;
  next) next_number ;;
  -h | --help | "") sed -n '3,27p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command: ${command}" ;;
esac
