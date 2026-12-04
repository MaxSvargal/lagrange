#!/usr/bin/env bash
# Stop: an orchestrator session (one that ran `mix lagrange.loop brief
# --orchestrator`, so gatehouse/orchestrator-client-<id> exists under the
# git common directory) ends no turn asleep (coding-loop/FR-756). With no
# gatehouse/orchestrator-wait-<id> marker naming a live process, the stop is
# blocked once with the instruction to start the background inbox wait;
# with `stop_hook_active` set, the stop passes and one line is appended to
# orchestrator-client-<id>.asleep, which `window close` counts. Any other
# session, or a live wait, passes and writes nothing. No Elixir starts here;
# the hook always exits 0.
set -u
trap 'exit 0' ERR
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat) || exit 0
session=$(jq -r '.session_id // "" | tostring' <<<"$input" 2>/dev/null) || exit 0
dir=$(jq -r '.cwd // "" | tostring' <<<"$input" 2>/dev/null) || exit 0
active=$(jq -r '.stop_hook_active // false | tostring' <<<"$input" 2>/dev/null) || exit 0
case "$session" in "" | */* | .*) exit 0 ;; esac
[ -n "$dir" ] && [ -d "$dir" ] || exit 0

common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
client="$common/gatehouse/orchestrator-client-$session"
[ -f "$client" ] || exit 0

marker="$common/gatehouse/orchestrator-wait-$session"
if [ -f "$marker" ]; then
  pid=$(head -n 1 "$marker" 2>/dev/null | tr -d '[:space:]')
  case "$pid" in "" | *[!0-9]*) ;; *) kill -0 "$pid" 2>/dev/null && exit 0 ;; esac
fi

if [ "$active" = true ]; then
  date -u +%Y-%m-%dT%H:%M:%SZ >>"$client.asleep" 2>/dev/null || true
  exit 0
fi

jq -n '{
  decision: "block",
  reason: "The loop runs without this session, but nothing wakes it: start mix lagrange.loop inbox --for orchestrator --wait 600 in the background (run_in_background), then end the turn. Its exit, on a new item or the timeout, starts the next turn."
}'
