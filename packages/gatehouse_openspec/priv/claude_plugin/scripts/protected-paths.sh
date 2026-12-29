#!/usr/bin/env bash
# PreToolUse on Bash: a command that writes under a `readonly:` path of the
# repository's .gatehouse.exs is refused before it runs (verification/FR-1209).
# The command is split into shell words in Elixir
# (`mix gatehouse.openspec.protected_paths`), never matched by a pattern built
# from its text. Any problem of the guard itself, a missing mix or a
# repository without the task, lets the command through: the commit-time
# `readonly` step still judges the diff.
set -u

# A pipeline of `sed -n`, grep, `git grep`, cat, head, tail, ls and wc with
# no redirection, chaining, substitution, in-place edit or sed write only
# reads: it passes without starting mix.
read_only() {
  local seg segs
  case "$1" in '' | *'>'* | *'<'* | *';'* | *'&'* | *'`'* | *"\$("* | *$'\n'* | *'||'*) return 1 ;; esac
  IFS='|' read -r -a segs <<<"$1"
  for seg in "${segs[@]}"; do
    seg="${seg#"${seg%%[![:space:]]*}"}"
    case "$seg" in
      'sed -n '*)
        case "$seg" in *' -i'* | *' --in-place'*) return 1 ;; esac
        [[ $seg =~ [0-9\$/\;}][[:space:]]*[wWe] ]] && return 1
        ;;
      'git grep '*) case "$seg" in *' -O'* | *' --open-files'*) return 1 ;; esac ;;
      grep | 'grep '* | 'cat '* | 'head '* | 'tail '* | ls | 'ls '* | 'wc '*) ;;
      *) return 1 ;;
    esac
  done
  return 0
}

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0
read_only "$(jq -r '.tool_input.command // ""' <<<"$input" 2>/dev/null)" && exit 0
cwd=$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null) || exit 0
[ -n "$cwd" ] && [ -d "$cwd" ] || exit 0

root=$cwd
while [ "$root" != / ] && [ ! -f "$root/.gatehouse.exs" ]; do root=$(dirname "$root"); done
[ -f "$root/.gatehouse.exs" ] || exit 0

# shellcheck source=gate-lib.sh
. "$(dirname "$0")/gate-lib.sh"
out=$(printf '%s' "$input" | prepared_mix "$root" gatehouse.openspec.protected_paths 2>/dev/null)
status=$?
if [ "$status" -eq 2 ]; then
  printf '%s\n' "$out" | sed -n 's/^PROTECTED_PATH_DENIED: //p' | tail -n 1 >&2
  exit 2
fi
exit 0
