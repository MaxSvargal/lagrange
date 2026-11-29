#!/usr/bin/env bash
# PostToolUse on Edit and Write: an edited test file runs from its nearest
# mix.exs, with the deps and build paths its checkout's stamp records, and a
# failure goes back to the agent. A nested project with no deps/ of its own
# (a monorepo package) and no deps path reads the deps/ of the nearest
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

# A prepared checkout's stamp names the deps and build paths it was
# prepared with; the test runs with those, not the hook's
# (verification/FR-1051). A checkout with no stamp keeps the hook's own.
stamp=$root/_build/gatehouse_prepared
if [ -f "$stamp" ]; then
  for var in MIX_DEPS_PATH MIX_BUILD_PATH; do
    value=$(sed -n "s/^$var=//p" "$stamp" | head -n 1)
    if [ -n "$value" ]; then export "$var=$value"; else unset "$var"; fi
  done
fi

if [ -z "${MIX_DEPS_PATH:-}" ] && [ ! -d "$dir/deps" ] && [ -d "$root/deps" ]; then
  export MIX_DEPS_PATH="$root/deps"
fi

# verification/FR-1300: mix runs with the checkout's own kit checkout.
# shellcheck source=gate-lib.sh
. "$(dirname "$0")/gate-lib.sh"
if ! output=$(cd "$dir" && kit_export "$dir" && mix test "$file" 2>&1); then
  printf '%s\n' "$output" >&2
  exit 2
fi
