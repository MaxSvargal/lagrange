#!/usr/bin/env bash
# PreToolUse on Bash: a command that writes under a `readonly:` path of the
# repository's .gatehouse.exs is refused before it runs (verification/FR-1209).
# The command is split into shell words in Elixir
# (`mix gatehouse.openspec.protected_paths`), never matched by a pattern built
# from its text. Any problem of the guard itself, a missing mix or a
# repository without the task, lets the command through: the commit-time
# `readonly` step still judges the diff.
set -u

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0
cwd=$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null) || exit 0
[ -n "$cwd" ] && [ -d "$cwd" ] || exit 0

root=$cwd
while [ "$root" != / ] && [ ! -f "$root/.gatehouse.exs" ]; do root=$(dirname "$root"); done
[ -f "$root/.gatehouse.exs" ] || exit 0

stamp=$root/_build/gatehouse_prepared
if [ -f "$stamp" ]; then
  for var in MIX_DEPS_PATH MIX_BUILD_PATH; do
    value=$(sed -n "s/^$var=//p" "$stamp" | head -n 1)
    if [ -n "$value" ]; then export "$var=$value"; else unset "$var"; fi
  done
fi

# verification/FR-1300: mix runs with the checkout's own kit checkout.
# shellcheck source=gate-lib.sh
. "$(dirname "$0")/gate-lib.sh"
out=$(cd "$root" && kit_export "$root" && printf '%s' "$input" | mix gatehouse.openspec.protected_paths 2>/dev/null)
status=$?
if [ "$status" -eq 2 ]; then
  printf '%s\n' "$out" | sed -n 's/^PROTECTED_PATH_DENIED: //p' | tail -n 1 >&2
  exit 2
fi
exit 0
