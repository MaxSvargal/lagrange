## ADDED Requirements

### Requirement: `model-access/FR-073` — a stage declares external MCP servers beside its grant

A stage SHALL declare external MCP servers as a list of modules implementing one
behaviour, under the `tools` concern of its role options. The model's MCP config
SHALL hold every declared server and the stage's tool grant together, each under
its own name, and neither SHALL replace the other. A stage with no grant SHALL
still hold its declared servers, with the child's network narrowed to the egress
proxy as it is for a grant. Either invocation kind SHALL offer the same declared
tools under the same names. A module that does not implement the behaviour, or a
server name that collides with the platform's own server or another on the stage,
SHALL refuse the build with an error naming both.

#### Scenario: a grant and a server together {#model-access/FR-073/S1}
- **GIVEN** a stage with `grants: :run` and one declared server, launched with a scripted model
- **WHEN** the launch's MCP config is read
- **THEN** it holds the platform's server and the declared server, each with its own URL on the egress proxy

#### Scenario: a server with no grant {#model-access/FR-073/S2}
- **GIVEN** a stage with `grants: :none` and one declared server
- **WHEN** it launches
- **THEN** the config holds only the declared server, and the child's network reaches only the egress proxy

#### Scenario: either kind offers the same tools {#model-access/FR-073/S3}
- **GIVEN** a stage with one declared server whose fake answers `tools/list` with `render`
- **WHEN** it launches once per invocation kind
- **THEN** both are offered `render` under the same name

#### Scenario: a bad declaration refuses the build {#model-access/FR-073/S4}
- **WHEN** a stage names a module that does not implement the behaviour, or two servers that answer one name
- **THEN** compiling it fails with an error naming the module or both servers

### Requirement: `model-access/FR-074` — a declared server runs confined, over stdio, and ends with its invocation

The platform SHALL start each declared server as its own process for the length
of the invocation, speak to it over stdin and stdout, and forward the model's
requests to it from the egress proxy. Its environment SHALL hold only the
variables its module declares, its file system only the paths its module
declares, and its network nothing, or one loopback port its module declares. Its
process SHALL end with the invocation, and its stderr SHALL be kept up to a bound
on the invocation's record. A failed or timed-out call SHALL reach the model as a
tool error it can read, and the loop SHALL continue. A host that cannot enforce
the confinement SHALL never start the server, and the stage SHALL end as
unavailable with a sentence a person can read, with the release still starting
and a boot warning naming the server.

#### Scenario: a tool call reaches the server over stdio {#model-access/FR-074/S1}
- **GIVEN** a stage with a declared fake server scripted to answer `render`
- **WHEN** the scripted model calls `render` with `{"scene": 1}`
- **THEN** the fake receives a `tools/call` naming those arguments on stdin, and the model receives its answer

#### Scenario: the server holds only what its module declares {#model-access/FR-074/S2}
- **GIVEN** a server module declaring the variable `SCENE_MODE`, one work directory and network none
- **WHEN** it starts on a host running the fake confinement mechanism
- **THEN** the mechanism receives exactly that path and network, and the fake's environment holds `SCENE_MODE` and no platform credential

#### Scenario: the server ends with its invocation {#model-access/FR-074/S3}
- **WHEN** the run holding a stage with a declared server is cancelled while a tool call is open
- **THEN** the call returns a tool error, the server's process is gone, and none is left after the stage ends

#### Scenario: a crashed server is a tool error {#model-access/FR-074/S4}
- **GIVEN** a fake server scripted to write to stderr and exit during `render`
- **WHEN** the model calls `render`
- **THEN** the model receives a tool error and the loop continues
- **AND** the invocation's record holds the stderr, cut at the bound

#### Scenario: a host that cannot confine starts nothing {#model-access/FR-074/S5}
- **GIVEN** a confinement mechanism that answers `cannot_enforce`
- **WHEN** a stage with a declared server starts
- **THEN** no server process starts, no model call is made, and the stage ends as unavailable with its sentence
- **AND** the boot checks reported a warning naming the server, and the release started

## MODIFIED Requirements

### Requirement: `model-access/FR-027` — a launch carries the resolved profile, and nothing else decides it

A delegated launch for a stage pass or a lane SHALL pass the resolved
profile (`agents/FR-275`):

- the tier's model and fallback model as full ids (`model-access/FR-024`);
- the rung's effort;
- the max turns;
- the built-in tools as an explicit list;
- the provider's environment.

Its MCP grant SHALL hold only the platform tools the profile allows, with each
tool's ceiling unchanged. Beside the grant its config SHALL hold only the servers
its stage declares (`model-access/FR-073`). No profile layer SHALL set
`--tools default`. It survives only as a role's shipped default, until that
role's allowlist is narrowed.

The provider environment SHALL be set from the platform's own credentials
for that provider (`model-access/FR-019`):

| Provider | Environment |
|---|---|
| anthropic | none added |
| bedrock | `CLAUDE_CODE_USE_BEDROCK=1` with the region |
| vertex | `CLAUDE_CODE_USE_VERTEX=1` with the project and region |

A provider whose credentials are absent SHALL NOT be bound to a tier
(`model-access/FR-028`).

#### Scenario: an allowlist reaches the child {#model-access/FR-027/S1}

- **WHEN** the verifier's profile allows `Read`, `Grep`, `Glob` and `Bash`,
  and the platform tool `inspect_app`
- **THEN** the child's init event reports exactly those built-in tools, and
  its MCP server offers only `inspect_app`, not the `render` its run grant
  also holds

#### Scenario: a tier on bedrock launches on bedrock {#model-access/FR-027/S2}

- **WHEN** the `reasoning` tier is bound to a model on `bedrock`
- **THEN** a stage on that tier launches with the bedrock environment and the
  bedrock model id

#### Scenario: an undeclared server never reaches the child {#model-access/FR-027/S3}

- **WHEN** a stage declares no server, and a caller's options name an
  `mcp_config` holding one
- **THEN** the launch's config holds only the stage's grant
