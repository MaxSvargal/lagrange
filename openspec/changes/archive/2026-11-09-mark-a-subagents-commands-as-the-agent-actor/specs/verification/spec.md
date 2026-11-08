## ADDED Requirements

### Requirement: `verification/FR-1162` - a subagent's Bash commands run as the agent actor

The plugin's `PreToolUse` hook for `Bash` SHALL, when its input holds a non-empty `agent_id`, print a `hookSpecificOutput` whose `updatedInput` is the input's `tool_input` with `command` prefixed by `export GATEHOUSE_ACTOR=agent; `, and SHALL set no `permissionDecision`. When the input holds no `agent_id` it SHALL print nothing, so the main session's commands are unchanged.

#### Scenario: a subagent's command runs as the agent {#verification/FR-1162/S1}
- **GIVEN** an input with `agent_id` and the command `printenv GATEHOUSE_ACTOR`
- **WHEN** the hook runs and `bash` runs the output's `updatedInput.command` with `GATEHOUSE_ACTOR` unset
- **THEN** it prints `agent`

#### Scenario: the main session is untouched {#verification/FR-1162/S2}
- **GIVEN** an input with no `agent_id`
- **WHEN** the hook runs
- **THEN** it prints nothing and exits 0

#### Scenario: other input fields and the decision are kept {#verification/FR-1162/S3}
- **GIVEN** an input with `agent_id` and a `tool_input` holding `command` and `description`
- **WHEN** the hook runs
- **THEN** `updatedInput.description` equals the original and the output holds no `permissionDecision`

### Requirement: `verification/FR-1163` - the actor hook never fails a command

The hook SHALL exit 0 and print nothing when its input is not valid JSON, when `command` is not a string, or when the command already starts with `export GATEHOUSE_ACTOR=agent; `.

#### Scenario: malformed input passes through {#verification/FR-1163/S1}
- **WHEN** the hook receives `not json` and an input whose `command` is a number
- **THEN** it prints nothing and exits 0

#### Scenario: a prefixed command is not prefixed twice {#verification/FR-1163/S2}
- **GIVEN** an input with `agent_id` whose command starts with `export GATEHOUSE_ACTOR=agent; `
- **WHEN** the hook runs
- **THEN** it prints nothing and exits 0
