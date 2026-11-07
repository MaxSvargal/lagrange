## ADDED Requirements

### Requirement: `model-access/FR-075` - a harness kind runs one turn with only the tools and MCP servers it is given

Each harness kind SHALL run one turn from a prompt with a given working
directory and return the session, the final text and the closing note
validated against the given schema. It SHALL run only the tools it is
given and no MCP server it is not given, whatever the working
directory's or the account's configuration declares, and SHALL keep the
deny hooks of the product's project settings, by a mechanism the kind
declares. A kind SHALL declare `:none` for an item it cannot meet.

#### Scenario: one turn from a prompt {#model-access/FR-075/S1}
- **GIVEN** each kind's recorded fixture of a turn that edits a file and ends with a closing note
- **WHEN** the kind reads it
- **THEN** it returns the session, the final text and a note that validates against the schema

#### Scenario: a project's MCP server stays out {#model-access/FR-075/S2}
- **GIVEN** a working directory whose `.mcp.json` and `.cursor/mcp.json` name the `lagrange-loop` server
- **WHEN** a turn of each kind runs there
- **THEN** the recorded session lists no `lagrange-loop` tool and starts no `lagrange-loop` process

#### Scenario: tools narrowed {#model-access/FR-075/S3}
- **GIVEN** a turn given read and edit tools only
- **WHEN** the model asks to run a shell command
- **THEN** the call is denied and the turn goes on

#### Scenario: the product's deny hook {#model-access/FR-075/S4}
- **GIVEN** project settings whose hook denies reading `secret/`
- **WHEN** a turn of a kind that declares a guard mechanism tries to read `secret/a.txt`
- **THEN** the read is denied, and a kind that declares `:none` for guards is refused for that product, naming the hook

### Requirement: `model-access/FR-076` - each harness kind reads a usage limit as a refusal and reports usage or says it cannot

Each harness kind SHALL classify its harness's usage-limit answer as
refused for `:quota`, with `retry_after_ms` up to the reset time it
names or none when it names none, and its rate limit as `:rate_limit`,
and SHALL NOT classify either as a success. Each kind SHALL report a
turn's token usage per model from its harness, or SHALL report
`:not_reported` when its harness gives none, and SHALL NOT report zeros
for usage it did not read.

#### Scenario: a Codex limit with a reset {#model-access/FR-076/S1}
- **WHEN** a recorded `codex_cli` turn ends on the harness's usage-limit error with a reset time
- **THEN** the turn is refused for `:quota` with `retry_after_ms` up to that time

#### Scenario: a Cursor limit with no reset {#model-access/FR-076/S2}
- **WHEN** a recorded `cursor_cli` turn ends on the harness's limit message naming no time
- **THEN** the turn is refused for `:quota` with no `retry_after_ms`

#### Scenario: an API key's limits {#model-access/FR-076/S3}
- **WHEN** an `api` turn meets HTTP 429 with a `retry-after` of 30 seconds, and later a spend-limit answer
- **THEN** the first is refused for `:rate_limit` with `retry_after_ms` 30000, and the second for `:quota`

#### Scenario: usage reported {#model-access/FR-076/S4}
- **WHEN** a recorded `codex_cli` turn ends with input, cached input and output token counts
- **THEN** the kind reports them for the turn's model, and leaves the classes the harness does not report empty, not zero

#### Scenario: usage not reported {#model-access/FR-076/S5}
- **WHEN** a turn of a kind that declares `:not_reported` ends
- **THEN** its usage is `:not_reported`, and no token count of zero is returned
