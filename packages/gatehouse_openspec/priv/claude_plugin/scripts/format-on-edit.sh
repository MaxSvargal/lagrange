#!/usr/bin/env bash
# PostToolUse on Edit, Write and MultiEdit: an edited Elixir file under a
# directory holding .gatehouse.exs is formatted from that root with the
# deps and build paths its stamp records, else the root's own deps/. It
# never blocks the edit.
set -u

file=$(jq -r '.tool_input.file_path // ""' <<<"$(cat)")
case "$file" in
  *.ex | *.exs | *.heex | *.leex) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0

root=$(dirname "$file")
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
if ! output=$(cd "$root" && kit_export "$root" && mix format "$file" 2>&1); then
  printf '%s\n' "$output" >&2
fi
exit 0
