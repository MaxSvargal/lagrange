#!/usr/bin/env bash
# SessionStart: runs deps.get, compile and gatehouse.githooks in the
# checkout holding the input's cwd (testing/FR-1003). A failed step goes to
# the agent as context and never blocks the session.
set -u

dir=$(jq -r '.cwd // ""' <<<"$(cat)")
[ -n "$dir" ] || dir=$PWD
while [ "$dir" != / ] && [ ! -f "$dir/.gatehouse.exs" ]; do dir=$(dirname "$dir"); done
[ -f "$dir/.gatehouse.exs" ] || exit 0
cd "$dir" || exit 0

for step in deps.get compile gatehouse.githooks; do
  if ! output=$(mix "$step" 2>&1); then
    jq -n --arg text "gatehouse could not prepare $dir: \`mix $step\` failed. Run it there before \`mix precommit\`, which fails until it passes. Its output ends:
$(tail -n 20 <<<"$output")" \
      '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $text}}'
    exit 0
  fi
done
