## ADDED Requirements

### Requirement: `coding-loop/FR-2160` - a coder may start the scout, a read-only subagent on a cheap model

The coder's tool list SHALL include `Agent`. The coder's argv SHALL define one agent, `scout`, with the tools `Read`, `Grep` and `Glob` and the model of `loop: [models: [scout:]]`, default `"haiku"`, SHALL deny the agent CLI's built-in agent types, and the turn's environment SHALL set the CLI's subagent model to the scout's. The coder's system prompt SHALL tell it to give the scout any question that needs more than three files read and to ask for file:line answers. The planner and reviewer SHALL get none of this. Config load SHALL refuse a scout model it does not validate.

#### Scenario: the coder's argv and environment {#coding-loop/FR-2160/S1}
- **GIVEN** a coder turn under the default settings
- **WHEN** its argv and environment are built
- **THEN** `--tools` holds `Agent`, `--agents` defines `scout` with `Read,Grep,Glob` and `haiku`, the built-in agent types are denied, and the subagent model variable is `haiku`; a reviewer turn's argv holds none of these

#### Scenario: a product's scout model {#coding-loop/FR-2160/S2}
- **GIVEN** `loop: [models: [scout: "sonnet"]]`
- **WHEN** a coder turn's argv is built
- **THEN** the scout and the subagent model variable name `sonnet`

### Requirement: `coding-loop/FR-2161` - the scout's calls and tokens are recorded apart

The `turn` event SHALL record the calls and token classes of stream events that carry a parent tool use id as `scout` figures, apart from the coder's, and `metrics --tokens` SHALL give them rows of role `scout`. When the stream reports one usage total for the turn that already holds the subagent's tokens, the coder's figures SHALL be that total minus the scout's.

#### Scenario: a recorded stream with a scout call {#coding-loop/FR-2161/S1}
- **GIVEN** a recorded coder stream in which the coder starts the scout once and the scout makes three calls
- **WHEN** its turn figures are taken
- **THEN** `scout_calls` is 3, the scout's token classes are the sum of its calls, and the coder's figures hold none of them

### Requirement: `coding-loop/FR-2162` - coder sessions keep what varies out of the cached prefix

The coder's argv SHALL carry `--exclude-dynamic-system-prompt-sections`, and the coder's settings SHALL set `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS` to `1`, `CLAUDE_CODE_PROMPT_CACHE_TTL` to `1h` and `BASH_MAX_OUTPUT_LENGTH` to `loop: [bash_output_chars:]`, default `15000`, beside the variables they set today.

#### Scenario: the defaults {#coding-loop/FR-2162/S1}
- **GIVEN** a coder turn under the default settings
- **WHEN** its argv and settings are built
- **THEN** the argv holds `--exclude-dynamic-system-prompt-sections`, and the settings' `env` holds the three variables with `1`, `1h` and `15000` and still holds `BASH_DEFAULT_TIMEOUT_MS`

#### Scenario: a product's output cap {#coding-loop/FR-2162/S2}
- **GIVEN** `loop: [bash_output_chars: 40000]`
- **WHEN** the settings are built
- **THEN** `BASH_MAX_OUTPUT_LENGTH` is `40000`
