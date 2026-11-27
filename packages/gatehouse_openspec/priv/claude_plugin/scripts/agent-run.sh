#!/usr/bin/env bash
# SubagentStart and SubagentStop: appends an `agent_run` event at each, from
# which the ingest derives `agent.run` for a machine without a loop
# (observability/FR-040), and, outside a loop turn, keeps one file per running
# subagent under the checkout's gatehouse directory, which a loop's state
# reporter sends as `agent.run/<id>` (observability/FR-022); in a loop turn the
# runner keeps that file. Never blocks the agent.
set -u

input=$(cat)
event=$(jq -r '.hook_event_name // ""' <<<"$input" 2>/dev/null) || exit 0
id=$(jq -r '.agent_id // ""' <<<"$input" 2>/dev/null) || exit 0
cwd=$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null) || exit 0
case "$id" in "" | */* | .*) exit 0 ;; esac
[ -n "$cwd" ] || cwd=$PWD

common=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
dir="$common/gatehouse/agent-runs"
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)

case "$event" in
  SubagentStart) phase=start ;;
  SubagentStop) phase=stop ;;
  *) exit 0 ;;
esac

case "${GATEHOUSE_ACTOR:-}" in
  person | orchestrator | subagent | loop | unknown) actor=$GATEHOUSE_ACTOR ;;
  agent) [ "${GATEHOUSE_LOOP:-}" = 1 ] && actor=loop || actor=subagent ;;
  runner) actor=loop ;;
  "") [ "${CLAUDECODE:-}" = 1 ] && actor=orchestrator || actor=person ;;
  *) actor=unknown ;;
esac

if [ "$(basename "$common")" = .git ]; then repo=$(basename "$(dirname "$common")"); else repo=$(basename "$common" .git); fi
lane=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null) || lane=""
sha=$(git -C "$cwd" rev-parse HEAD 2>/dev/null) || sha=""
mkdir -p "$common/gatehouse" &&
  jq -c --arg at "$now" --arg phase "$phase" --arg actor "$actor" --arg repo "$repo" \
    --arg lane "$lane" --arg sha "$sha" --arg eid "$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')" \
    '{v: 1, at: $at, kind: "agent_run", source: "agent-run.sh", actor: $actor, ctx: "inferred",
      repo: $repo, lane: (if $lane == "" then null else $lane end),
      sha: (if $sha == "" then null else $sha end), id: $eid,
      data: {phase: $phase, agent: .agent_id, agent_type: .agent_type, session: .session_id}}' <<<"$input" >>"$common/gatehouse/events.jsonl"

[ "${GATEHOUSE_LOOP:-}" = 1 ] && exit 0

case "$phase" in
  start)
    mkdir -p "$dir" || exit 0
    jq -c --arg since "$now" \
      '{session: .session_id, kind: .agent_type, since: $since}' <<<"$input" >"$dir/$id.json.tmp" &&
      mv "$dir/$id.json.tmp" "$dir/$id.json"
    ;;
  stop)
    rm -f "$dir/$id.json"
    ;;
esac
exit 0
