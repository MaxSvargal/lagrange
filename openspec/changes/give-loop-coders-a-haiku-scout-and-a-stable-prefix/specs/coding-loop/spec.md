## ADDED Requirements

### Requirement: `coding-loop/FR-2160` - a coder may start the scout, a read-only subagent on a cheap model

The coder's tool list SHALL include `Agent`. The coder's argv SHALL define one agent, `scout`, with the tools `Read`, `Grep` and `Glob` and the model of `loop: [models: [scout:]]`, default `"haiku"`, and the turn's environment SHALL set the CLI's subagent model to the scout's. The loop's `PreToolUse` hook of `coding-loop/FR-481` SHALL deny an `Agent` call whose `subagent_type` is not `scout`, whatever agent types the CLI builds in or the checkout's `.claude/agents/` defines, because permission rules do not bind under the loop's permission mode. The scout's prompt SHALL cap it at eight files read and an answer of at most 300 words with file:line references. The coder's system prompt SHALL tell it to give the scout any question that needs more than three files read. Only coder turns and turns another requirement names (the brief of `coding-loop/FR-2164`) SHALL get the scout; reviewer turns and the planner's plan turns SHALL get none of this. `loop: [models: [scout: nil]]` SHALL drop the scout from every turn. Config load SHALL refuse a scout model it does not validate.

#### Scenario: the coder's argv and environment {#coding-loop/FR-2160/S1}
- **GIVEN** a coder turn under the default settings
- **WHEN** its argv and environment are built
- **THEN** `--tools` holds `Agent`, `--agents` defines `scout` with `Read,Grep,Glob` and `haiku`, the `PreToolUse` hook is present, and the subagent model variable is `haiku`; a reviewer turn's argv holds none of these

#### Scenario: an agent other than the scout is denied {#coding-loop/FR-2160/S3}
- **GIVEN** a coder turn in a checkout whose `.claude/agents/` defines `writer` with the `Edit` tool
- **WHEN** the coder calls `Agent` with `subagent_type` `writer`, then with `general-purpose`, then with `scout`
- **THEN** the hook denies the first two with a reason naming `scout` and allows the third

#### Scenario: a product's scout model {#coding-loop/FR-2160/S2}
- **GIVEN** `loop: [models: [scout: "sonnet"]]`
- **WHEN** a coder turn's argv is built
- **THEN** the scout and the subagent model variable name `sonnet`

### Requirement: `coding-loop/FR-2161` - the scout's calls and tokens are recorded apart

The `turn` event SHALL record the calls and token classes of stream events that carry a parent tool use id as `scout` figures, apart from the coder's, and `metrics --tokens` SHALL give them rows of role `scout`, with the count of scout calls whose context exceeded 100 000 tokens. When the stream's `result.usage` already holds the subagent's tokens, the coder's figures SHALL be that total minus the scout's; when it does not, the coder's figures SHALL be the total as reported. Which case holds SHALL come from the recorded stream of the agent CLI version the loop runs, not from a guess.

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
