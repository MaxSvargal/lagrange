## ADDED Requirements

### Requirement: `model-access/FR-078` - the delegated backend launches the CLI of the tier's provider and reads it as one harness

A delegated launch SHALL start the Codex CLI when its tier is bound to
an `:openai` model, and the Claude CLI for every other provider. A
Codex launch SHALL deliver its transcript, tool calls, result text,
usage and funding to the engine in the same event shapes a Claude
launch delivers, and SHALL record `codex_cli` as the harness kind of
the interaction. Usage the Codex CLI does not report SHALL be recorded
as not reported, never as zero.

#### Scenario: an OpenAI tier launches Codex {#model-access/FR-078/S1}
- **GIVEN** the `balanced` tier bound to an `:openai` model in the catalog
- **WHEN** a stage on that tier launches
- **THEN** the child is the Codex CLI with that model, and the interaction records the `codex_cli` kind and the model

#### Scenario: the engine reads a Codex turn like a Claude turn {#model-access/FR-078/S2}
- **GIVEN** a recorded Codex turn that reads a file, calls an engine tool and ends with a final message and token usage
- **WHEN** the stage reads it
- **THEN** the transcript lists both tool calls, the stage's text is the final message, and metering records the input, cached input and output tokens for that model

#### Scenario: a Codex turn with no usage line {#model-access/FR-078/S3}
- **GIVEN** a recorded Codex turn that ends without a usage line
- **WHEN** it is metered
- **THEN** its usage is recorded as not reported with an accounting gap, and no zero-token row is written

#### Scenario: other providers stay on Claude {#model-access/FR-078/S4}
- **WHEN** a stage on a tier bound to an `:anthropic` model launches
- **THEN** the child is the Claude CLI, with the arguments and environment it had before this change

### Requirement: `model-access/FR-079` - the ChatGPT sign-in is a host file, copied per launch and written back when refreshed

The platform SHALL authenticate a Codex launch only from the sign-in
file named by `CODEX_AUTH_FILE`, giving the child a private copy and
never the file's content on a command line or in an environment
variable. When the child leaves a copy refreshed after the host file's,
the platform SHALL write it back to the host file atomically, with no
two launches writing it at once. A missing or unreadable file SHALL be
`:unauthenticated` availability before a slot is claimed.

#### Scenario: a refreshed sign-in is kept {#model-access/FR-079/S1}
- **GIVEN** a host file and a launch whose CLI refreshes its tokens
- **WHEN** the launch ends, successfully or not
- **THEN** the host file holds the refreshed tokens, and the next launch's copy carries them

#### Scenario: two launches refresh at once {#model-access/FR-079/S2}
- **GIVEN** two launches that both leave refreshed copies
- **WHEN** both end at the same moment
- **THEN** the host file holds the copy with the later refresh time, written whole, and neither write is interleaved with the other

#### Scenario: no sign-in on the host {#model-access/FR-079/S3}
- **GIVEN** `CODEX_AUTH_FILE` unset, or naming a file that does not exist
- **WHEN** a stage on a Codex tier is admitted
- **THEN** the backend is reported unavailable with reason `:unauthenticated` before a slot is claimed, and no child starts

#### Scenario: the sign-in stays out of argv and env {#model-access/FR-079/S4}
- **WHEN** a Codex child starts
- **THEN** no argument and no environment variable of the child carries a token from the sign-in file, and the copy is readable only by the platform's user

### Requirement: `model-access/FR-080` - a tier's fallback binding serves when its CLI is signed out or spent

A tier MAY name a fallback binding on the other harness kind. A launch
whose kind is unavailable, or whose CLI refuses it for `:quota` or
`:rate_limit` before its first tool call, SHALL run on the fallback in a
fresh session, and the run SHALL record the kind it asked for, the kind
that served and the reason. A refusal after the first tool call SHALL
leave the stage to its existing retry, which uses the fallback while the
first kind stays refused. A tier with no fallback SHALL behave as
before this change.

#### Scenario: Claude signed out, Codex serves {#model-access/FR-080/S1}
- **GIVEN** `balanced` bound to a Claude model with a Codex fallback, and no Claude credential on the host
- **WHEN** a stage on `balanced` is admitted
- **THEN** it launches the Codex CLI without waiting, and the run records `claude_cli` asked, `codex_cli` served, reason `:unauthenticated`

#### Scenario: a spent subscription before the first tool call {#model-access/FR-080/S2}
- **GIVEN** a recorded Claude turn refused for `:quota` before any tool call, on a tier with a Codex fallback
- **WHEN** the launch is refused
- **THEN** the same prompt runs on the Codex fallback in a fresh session, and the stage sees one result

#### Scenario: refused after work began {#model-access/FR-080/S3}
- **GIVEN** a Codex turn refused for `:rate_limit` after two tool calls, on a tier with a Claude fallback
- **WHEN** the stage retries by its policy
- **THEN** the retry launches the Claude fallback, and the interrupted turn's events are metered

#### Scenario: both kinds unavailable {#model-access/FR-080/S4}
- **GIVEN** neither CLI can authenticate
- **WHEN** a stage is admitted
- **THEN** the run is held as today with `:unauthenticated`, naming both kinds

#### Scenario: no fallback named {#model-access/FR-080/S5}
- **GIVEN** a tier with no fallback and a spent subscription
- **WHEN** a stage on it launches
- **THEN** the launch is refused for `:quota` as before this change, and no other CLI starts

### Requirement: `model-access/FR-081` - a Codex child is confined like a Claude child

A Codex child SHALL run inside the same storage boundary and host
confinement as a Claude child, SHALL reach only the tools and the engine
MCP server its stage is given, SHALL NOT start an MCP server the working
directory or the host user's configuration declares, and SHALL hold
neither an API key nor the other harness's credential in its
environment.

#### Scenario: no credential of the other harness {#model-access/FR-081/S1}
- **GIVEN** `CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_API_KEY` and `OPENAI_API_KEY` set in the platform's environment
- **WHEN** a Codex child starts
- **THEN** none of them is in the child's environment

#### Scenario: a project's MCP server stays out {#model-access/FR-081/S2}
- **GIVEN** a workspace and a host `~/.codex/config.toml` that both declare an MCP server
- **WHEN** a Codex child runs there
- **THEN** the recorded turn lists only the engine's tools and starts no declared server

#### Scenario: a write outside the boundary {#model-access/FR-081/S3}
- **WHEN** a Codex child's shell command writes outside its workspace and storage path
- **THEN** the write is denied by the host confinement and the turn goes on

## MODIFIED Requirements

### Requirement: `model-access/FR-028` — a tier binds only to a model the catalog says can do the work

The platform SHALL keep a model catalog in code. For each Claude model,
and each OpenAI model the Codex CLI serves under a ChatGPT sign-in, it
records:

- its full id per provider;
- the effort levels it accepts;
- whether it supports tool use;
- the harness kind that runs it.

Binding a tier SHALL be refused, with the reason named, when:

- the model is not in the catalog;
- the provider does not carry it;
- it does not support tools;
- the provider's credentials are not configured;
- an effort used by any current ladder on that tier is not one it accepts;
- its fallback binding runs on the same harness kind as the tier.

At boot, a tier bound to a model the release's catalog no longer holds SHALL
fall back to its shipped default binding, and SHALL be reported on the admin
home page. It is not a boot failure.

#### Scenario: an unknown model is refused {#model-access/FR-028/S1}

- **WHEN** an operator binds `balanced` to `claude-sonnet-9`
- **THEN** the binding is refused because the catalog does not hold that model

#### Scenario: a retired model falls back {#model-access/FR-028/S2}

- **WHEN** a release removes the model the `fast` tier is bound to
- **THEN** the platform boots, the tier resolves to its shipped default, and
  the admin home page names the stale binding

#### Scenario: an OpenAI model binds on the Codex harness {#model-access/FR-028/S3}

- **WHEN** an operator binds `reasoning` to an `:openai` model the catalog holds
- **THEN** the binding is accepted, and its launches run on the `codex_cli` kind

#### Scenario: a fallback on the same kind is refused {#model-access/FR-028/S4}

- **WHEN** a tier bound to a Claude model names a Claude model as its fallback
- **THEN** the binding is refused, naming the fallback's kind
