#!/usr/bin/env bash
# PostToolUse on Edit and Write: an edited test file runs from its nearest
# mix.exs, and a failure goes back to the agent.
set -u

file=$(jq -r '.tool_input.file_path // ""' <<<"$(cat)")
case "$file" in
  *_test.exs) ;;
  *) exit 0 ;;
esac

dir=$(dirname "$file")
while [ "$dir" != / ] && [ ! -f "$dir/mix.exs" ]; do dir=$(dirname "$dir"); done
[ -f "$dir/mix.exs" ] || exit 0

if ! output=$(cd "$dir" && mix test "$file" 2>&1); then
  printf '%s\n' "$output" >&2
  exit 2
fi
