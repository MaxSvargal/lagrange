#!/usr/bin/env bash
# SubagentStart and SubagentStop: keeps one file per running subagent under
# the checkout's gatehouse directory, which the loop's state reporter sends as
# `agent.run/<id>` (observability/FR-022). Never blocks the agent.
set -u

input=$(cat)
event=$(jq -r '.hook_event_name // ""' <<<"$input" 2>/dev/null) || exit 0
id=$(jq -r '.agent_id // ""' <<<"$input" 2>/dev/null) || exit 0
cwd=$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null) || exit 0
case "$id" in "" | */* | .*) exit 0 ;; esac
[ -n "$cwd" ] || cwd=$PWD

common=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
dir="$common/gatehouse/agent-runs"

case "$event" in
  SubagentStart)
    mkdir -p "$dir" || exit 0
    jq -c --arg since "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      '{session: .session_id, kind: .agent_type, since: $since}' <<<"$input" >"$dir/$id.json.tmp" &&
      mv "$dir/$id.json.tmp" "$dir/$id.json"
    ;;
  SubagentStop)
    rm -f "$dir/$id.json"
    ;;
esac
exit 0
