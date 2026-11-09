#!/usr/bin/env bash
# PreToolUse on Bash: a command a subagent runs (the input holds agent_id)
# starts with GATEHOUSE_ACTOR=agent; the main session's input is left
# alone. Any parse problem passes the input through (verification/FR-1162,
# verification/FR-1163).
set -u

prefix='export GATEHOUSE_ACTOR=agent; '
command -v jq >/dev/null 2>&1 || exit 0

jq -c --arg prefix "$prefix" '
  if ((.agent_id // "") | tostring | length) > 0
     and ((.tool_input.command? | type) == "string")
     and ((.tool_input.command | startswith($prefix)) | not)
  then {hookSpecificOutput: {hookEventName: "PreToolUse",
        updatedInput: (.tool_input | .command = $prefix + .command)}}
  else empty end' 2>/dev/null || true
exit 0
