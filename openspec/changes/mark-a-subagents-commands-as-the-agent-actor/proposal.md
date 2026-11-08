## Why

`Gatehouse.OpenSpec.Status.approval_findings/3` reports only for the actor `:agent`, read from `GATEHOUSE_ACTOR`. A Claude Code subagent inherits the main session's environment, where the variable is unset, so a lane agent counts as a person: one set its change to `status: in-progress` with no approval and `mix precommit` stayed green.

## What Changes

- A plugin `PreToolUse` hook for `Bash` (`actor-env.sh`) rewrites a command whose hook input holds `agent_id` (the field Claude Code adds only when a subagent makes the call) to start with `export GATEHOUSE_ACTOR=agent;` (`verification/FR-1162`).
- The main session's input has no `agent_id` and is left unchanged, so the orchestrator stays a person (`verification/FR-1162`).
- On any parse failure, or when the command already sets the actor, the hook passes the input through unchanged and exits 0 (`verification/FR-1163`).

## Non-Goals

- Refusing a subagent's command; the approval gates do that once the actor is `agent`.
- Covering a tool other than `Bash`.

## Impact

- `packages/gatehouse_openspec`: `priv/claude_plugin/scripts/actor-env.sh`, `priv/claude_plugin/hooks/hooks.json`, `test/claude_plugin_actor_env_test.exs`.
- Capability: `verification`.

## Consumers

- Every subagent of a session with the plugin: its Bash commands run as the agent actor.
  Cost: one `jq` run per Bash call.
  Escape hatch: none needed; a failure passes the command through.
