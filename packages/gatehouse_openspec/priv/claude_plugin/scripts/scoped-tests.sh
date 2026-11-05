#!/usr/bin/env bash
# PostToolUse on Edit and Write: an edited test file runs from its nearest
# mix.exs, and a failure goes back to the agent. A nested project with no
# deps/ of its own (a monorepo package) reads the deps/ of the nearest
# directory holding .gatehouse.exs, as the gates run it.
set -u

file=$(jq -r '.tool_input.file_path // ""' <<<"$(cat)")
case "$file" in
  *_test.exs) ;;
  *) exit 0 ;;
esac

dir=$(dirname "$file")
while [ "$dir" != / ] && [ ! -f "$dir/mix.exs" ]; do dir=$(dirname "$dir"); done
[ -f "$dir/mix.exs" ] || exit 0

root=$dir
while [ "$root" != / ] && [ ! -f "$root/.gatehouse.exs" ]; do root=$(dirname "$root"); done
if [ -z "${MIX_DEPS_PATH:-}" ] && [ ! -d "$dir/deps" ] && [ -d "$root/deps" ]; then
  export MIX_DEPS_PATH="$root/deps"
fi

if ! output=$(cd "$dir" && mix test "$file" 2>&1); then
  printf '%s\n' "$output" >&2
  exit 2
fi
