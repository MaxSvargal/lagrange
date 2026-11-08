## Context

`Gatehouse.Actor.current/0` reads `GATEHOUSE_ACTOR`. The `PreToolUse` input carries `agent_id` only for a call made inside a subagent, and `hookSpecificOutput.updatedInput` replaces the tool's arguments.

## Decisions

### D1. Prefix the command, keep the rest of the input

For a subagent call the hook prints `hookSpecificOutput` with `hookEventName` `PreToolUse` and `updatedInput` set to the original `tool_input` with `command` replaced by `export GATEHOUSE_ACTOR=agent; ` followed by the original. It sets no `permissionDecision`, so permission checks are unchanged.

### D2. Never fails a command

Empty output and exit 0 mean pass through. The hook does that when `jq` is missing, the input is not JSON, `agent_id` is absent or empty, `command` is not a string, or the command already starts with the export.

## Enforcement

- `verification/FR-1162/S1` to `S3` and `verification/FR-1163/S1` to `S2`: `packages/gatehouse_openspec/test/claude_plugin_actor_env_test.exs`, which runs the rewritten command in `bash`.
