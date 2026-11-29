#!/usr/bin/env bash
# PreToolUse on Bash in a coder turn (coding-loop/FR-480, coding-loop/FR-481).
# Refuses an in-turn gate, a waiting shell and a background job: the first
# rule of turn-waits.rules whose ERE matches the command (quoted strings
# removed, so a word inside an argument passes) or, for the `background`
# rule, the call's `run_in_background`, exits 2 with its one-line reason on
# stderr, which the coder reads in the same turn. Every other call goes on to
# read-cap.sh, which caps the output of a read.
set -u

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

input=$(cat)
command=$(jq -r '.tool_input.command // ""' <<<"$input") || exit 0
background=$(jq -r '.tool_input.run_in_background // false' <<<"$input") || exit 0
plain=$(printf '%s\n' "$command" | sed -E -e "s/'[^']*'//g" -e 's/"([^"\\]|\\.)*"//g')

while IFS=$'\t' read -r name regex instead; do
  case "$name" in '' | '#'*) continue ;; esac
  if [ "$name" = background ]; then subject=$background; else subject=$plain; fi
  if printf '%s\n' "$subject" | grep -Eq -- "$regex"; then
    printf 'turn-waits: %s refused. Instead: %s\n' "$name" "$instead" >&2
    exit 2
  fi
done <"$here/turn-waits.rules"
exec bash "$here/read-cap.sh" <<<"$input"
