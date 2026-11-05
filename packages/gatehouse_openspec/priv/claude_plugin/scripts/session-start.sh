#!/usr/bin/env bash
# SessionStart: prepares the checkout holding the input's cwd once per
# mix.lock (testing/FR-1003). deps.get, compile and gatehouse.githooks run in
# the gates' env; the stamp _build/gatehouse_prepared holds the lock's hash
# and the env once all three pass, and a matching stamp runs only
# gatehouse.githooks. A failed step goes to the agent as context and never
# blocks the session.
set -u

dir=$(jq -r '.cwd // ""' <<<"$(cat)")
[ -n "$dir" ] || dir=$PWD
while [ "$dir" != / ] && [ ! -f "$dir/.gatehouse.exs" ]; do dir=$(dirname "$dir"); done
[ -f "$dir/.gatehouse.exs" ] || exit 0
cd "$dir" || exit 0

export MIX_ENV=${MIX_ENV:-test}
stamp=_build/gatehouse_prepared
lock=$({ cat mix.lock 2>/dev/null || true; } | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1)
want="$lock $MIX_ENV"

failed() {
  jq -n --arg text "gatehouse could not prepare $dir: \`mix $1\` failed. Run it there before \`mix precommit\`, which fails until it passes. Its output ends:
$(tail -n 20 <<<"$2")" \
    '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $text}}'
}

steps="deps.get compile gatehouse.githooks"
[ -f "$stamp" ] && [ -d deps ] && [ "$(cat "$stamp")" = "$want" ] && steps=gatehouse.githooks

for step in $steps; do
  if ! output=$(mix "$step" 2>&1); then
    failed "$step" "$output"
    exit 0
  fi
done

[ "$steps" = gatehouse.githooks ] || { mkdir -p _build && echo "$want" >"$stamp"; }
exit 0
