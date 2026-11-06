#!/usr/bin/env bash
# SubagentStop: a subagent does not end its turn while a background shell it
# started still runs (verification/FR-1104). A job is running when the
# transcript holds its `backgroundTaskId` and, after it, neither a finished
# `<task-notification>` nor a `TaskStop` naming it. The stop is blocked once:
# with `stop_hook_active` set, or a transcript it cannot read, it passes.
set -u

input=$(cat)
[ "$(jq -r '.stop_hook_active // false' <<<"$input" 2>/dev/null)" = true ] && exit 0

transcript=$(jq -r '.agent_transcript_path // .transcript_path // ""' <<<"$input" 2>/dev/null)
[ -n "$transcript" ] && [ -r "$transcript" ] || exit 0

running=$(jq -rnR '
  def started: .toolUseResult? | objects | .backgroundTaskId | strings;
  def stopped:
    .message?.content? | arrays | .[] | objects
    | select(.type == "tool_use" and (.name == "TaskStop" or .name == "KillShell"))
    | .input | objects | (.task_id // .shell_id) | strings;
  def finished:
    .. | strings | select(contains("<task-notification>"))
    | split("<task-notification>")[]
    | select(test("<status>(completed|failed|killed|stopped)</status>"))
    | scan("<task-id>([^<]+)</task-id>")[0];
  reduce (inputs | fromjson? // empty) as $e ({};
    reduce ($e | started) as $id (.; .[$id] = true)
    | reduce ($e | stopped, finished) as $id (.; del(.[$id])))
  | keys | join(", ")
' "$transcript" 2>/dev/null) || exit 0

[ -n "$running" ] || exit 0

jq -n --arg ids "$running" '{
  decision: "block",
  reason: "Background jobs you started still run: \($ids). Wait for each with a Monitor until-loop, or stop it with TaskStop, then finish."
}'
