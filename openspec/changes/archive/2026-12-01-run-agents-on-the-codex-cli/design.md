## Context

See proposal.md, "Why". The delegated backend is `Lagrange.ModelAccess.Cli`:
`Cli.Args` builds `claude -p` stream-json arguments, `Cli.Env` builds the
child's environment from `CLAUDE_CODE_OAUTH_TOKEN`, `Cli.Launch` confines
the child (bwrap on Linux, sandbox-exec on macOS) inside its storage
path, `Cli.Stream` drives the port, and `Cli.Events` parses Claude
stream-json; `Lagrange.Engine.Roles.Model.Harness.Wire` and metering read
those Claude event shapes. `Catalog` carries Claude models on
`:anthropic`, `:bedrock`, `:vertex`, and `Tier.provider` accepts only those.

`schedule-coder-turns-across-credentials` (approved, not started) plans a
`codex_cli` harness kind for the loop's coders. This change writes the
`codex_cli` reader of `codex exec --json` first, for the engine's own
agents, so that change reads the same module instead of a second one.

The CLI as found on 2026-12-01 is under "Evidence".

## Goals / Non-Goals

**Goals:** one more harness kind behind the existing driver, read into
the existing event shapes; a per-tier fallback across kinds; the ChatGPT
sign-in handled without losing a rotated refresh token.

**Non-Goals:** a polymorphic `Wire`; a second driver module the engine
must choose; resuming a session across kinds.

## Decisions

### D1. One driver, a kind per launch, chosen by the tier's provider

`Cli.invoke/3` reads the resolved tier's provider: `:openai` selects the
`codex_cli` kind, everything else `claude_cli`. The kind picks its
argument builder, environment builder and line reader; `Cli.Launch`,
`Cli.Stream`'s port loop, the home lock and `Cli.Invoke`'s metering stay
shared. Alternative: a second `delegated_driver` module - rejected, the
engine binds one driver and the fallback (D4) must cross kinds inside one
invocation.

### D2. Codex events are translated into the harness's event shapes at the reader

The `codex_cli` reader translates into the shapes `Wire` already reads:

| Codex line | Harness event |
|---|---|
| `thread.started` | `system`/`init` with the thread id as session id, the launch's model (the line names none), `apiKeySource: "CODEX_AUTH_FILE"` read as the platform's funding, `harness_kind: "codex_cli"` |
| `item.completed` `agent_message` | `assistant` text block |
| `item.completed` `reasoning` | `assistant` thinking block |
| `item.started` `command_execution` / `file_change` / `mcp_tool_call` | `assistant` `tool_use` |
| `item.completed` of the same | `user` `tool_result` (and its `tool_use` when no start was read) |
| tool item `command_execution` | `Bash`, input `command`, result `aggregated_output`, error on a non-zero `exit_code` |
| tool item `file_change` | one `Write` (`kind: add`) or `Edit` (`update`, `delete`) per entry of `changes` |
| tool item `mcp_tool_call` | `mcp__<server>__<tool>`, input `arguments`, result `result.content` or `error.message` |
| `item.completed` `error` | nothing: a warning (`catalog_refused.jsonl` item 0), the turn goes on |
| `turn.completed` with `usage` | `result` with `usage` (`input_tokens`, `cache_read_input_tokens` from `cached_input_tokens`, `cache_creation_input_tokens` from `cache_write_input_tokens`, `output_tokens`; `reasoning_output_tokens` is counted within output), text = last agent message |
| `turn.completed` without `usage` | `result` with no `usage`: metered `:unmeterable`, never zero |
| `error`, then `turn.failed` | `result` with `is_error`, text = `turn.failed`'s `error.message`; a usage limit is refused `:quota` with the reset its "try again in" names, a rate limit (`429`) `:rate_limit`, a model the plan does not serve `:authentication` |

Alternative: teach `Wire` and metering a second vocabulary - rejected,
every reader would branch. The table is fixed from task 2.1's fixtures
(codex-cli 0.172.0); the usage-limit wording is classified from the
shape of `catalog_refused.jsonl`, since no limit was provoked.

Cost: Codex reports no dollar cost. Metering prices the tokens from the
catalog row; a model with no price follows
`hold-model-limits-for-an-unknown-region-or-price` (recorded as
unpriced, not zero).

### D3. Arguments and home

`codex exec --json --skip-git-repo-check -m MODEL -c model_reasoning_effort=EFFORT
--dangerously-bypass-approvals-and-sandbox -C CWD -` with the prompt on
stdin. The bypass flag is safe only because `Cli.Launch` confines the
child, exactly as the Claude path relies on `CLAUDE_CODE_BUBBLEWRAP`;
codex's own seatbelt cannot nest inside sandbox-exec. `CODEX_HOME` is
`<agent home>/.codex`, wiped per launch with the home, holding a
generated `config.toml` that names only the engine's MCP server
(`mcp_servers.<name>` with `enabled_tools` from the stage's tool set) and
nothing else; the host user's `~/.codex` is never read. A stage's tool
narrowing maps to `--sandbox`-equivalent confinement grants (read-only
stages get no write grant) and to `enabled_tools`; Codex's built-in
shell cannot be removed, so a stage whose tool set excludes the shell is
refused on `codex_cli` with `{:unsupported_tools, [...]}` and goes to
the fallback if one exists.

### D4. The fallback lives in `Cli.Invoke`, before metering closes

Each tier's binding in `Cli.Args` configuration may carry
`fallback: [provider:, model:, effort:]`. `Cli.Invoke.invoke_metered/5`:

1. asks the primary kind's `availability/0`; unavailable and a fallback
   exists → launch the fallback;
2. launches the primary; a refusal classified `:quota` or `:rate_limit`
   with no `tool_use` in its events → meters what
   arrived, then launches the fallback with the same prompt in a fresh
   session;
3. otherwise returns as today.

The kind that served and the reason are written on the invocation and
the run's model interaction (`015-FR-001/S1` already names the backend;
the kind joins it). A kind refused for `:quota` is remembered with its
`retry_after_ms` in the existing hold, so the stage's own retry (step 3
of `FR-080/S3`) starts on the fallback without probing the spent kind.
Alternative: a scheduler-level pick per stage - rejected as the loop's
problem, heavier than the engine needs.

### D5. The sign-in file

`CODEX_AUTH_FILE` names the host file (default unset → `codex_cli`
unavailable). At launch the platform copies it into `CODEX_HOME/auth.json`
(mode 0600, inside the confined home). After the child exits - any exit
- it compares `last_refresh` in the copy and the host file and, if the
copy is newer, writes it to a temp file beside the host file and renames
it over, holding a `:global` lock named by the file's path for the
compare-and-rename. A launch whose copied `last_refresh` is older than
the CLI's refresh age (8 days at 0.172; fixed by task 2.1) takes the same
lock for its whole run, so only one launch refreshes and the others read
its result. Alternatives: `CODEX_ACCESS_TOKEN` in env (operator declined:
expires in days, manual rotation); `OPENAI_API_KEY` (declined: pay per
token, not the subscription).

## Risks / Trade-offs

- [Two hosts share one ChatGPT sign-in] → a refresh on one invalidates
  the other's refresh token. Mitigation: one sign-in file per host; the
  host role documents it. Not enforced.
- [Codex event schema drifts between CLI versions] → the kind checks
  `codex --version` against the fixture versions at boot and reports a
  version with no fixture as unavailable (`:unsupported_version`), so
  the fallback serves.
- [ChatGPT plan's model catalog changes] → a model refused
  `model_not_in_accessible_catalog` is classified as `:unauthenticated`
  for that model, the fallback serves, and the admin home page names it.
- [A fallback doubles spend on a turn refused late] → only refusals with
  no tool call cross kinds within one invocation.

## Forward review

### Related changes

- `schedule-coder-turns-across-credentials`: overlaps on the `codex_cli`
  reader and its fixtures. This change writes them first and takes no
  dependency; that change's task 2.3 then adopts this reader for the
  loop's coders.
- `serve-the-gateway-on-the-openai-protocol`: unrelated (tenant apps'
  gateway, not the engine's agents).
- `hold-model-limits-for-an-unknown-region-or-price`: reused for an
  unpriced OpenAI model.

### Options

One-way door: the `fallback:` key and the `:openai` provider value are
read from configuration and stored on `model_tiers` rows.

1. Criteria: the stage readers stay unchanged; the fallback crosses kinds
   within one invocation; a product without Codex sees no change.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Kind inside `Cli`, translate at the reader (chosen) | one reader, one args/env pair | a third kind is one more triple | translation table drift | ~900 |
| B. Second driver module, engine picks | engine branches on driver | each kind touches the engine | fallback across drivers needs a new seam | ~1300 |
| C. Reuse the loop's `Lagrange.Loop.Agent` kinds from the engine | none if they existed | engine depends on the loop package | layer edge loop→engine inverted | n/a |

Switch if: a third harness kind needs a reader the shapes cannot hold.

### Load and time budget

One extra file copy (4 KB) and one stat per launch; a write-back at most
once per refresh (days). The fallback adds one launch only on a refusal.

### Complexity

O(events) per launch, as today.

### Resource bounds

No new process. One `:global` lock per sign-in file, held for a rename
(ms) or, for a refreshing launch, for that launch. A crash leaves at most
a stale temp file beside the host file, removed on the next write.

### Recursion and re-entry

A fallback launch never falls back again: the fallback binding carries
no fallback.

### Failure and degraded mode

Codex missing, signed out or spent → the Claude path serves (with a
fallback named) or the run is held with `:unauthenticated`/`:quota` as
today. The admin home page names the unavailable kind.

### Security and tenancy

The sign-in file is the operator's platform credential; it never reaches
argv, env, logs (`Cli.Redact` gains the token values) or a tenant. The
child keeps its confinement; `--dangerously-bypass-approvals-and-sandbox`
is passed only inside it, and `Cli.Launch` refuses to launch codex
unconfined (`{:cannot_confine, ...}` as today). Tenant keys stay
Anthropic-only and on `:api`.

### Public interface

New: `Tier.provider` value `:openai`; `fallback:` per tier in `Cli.Args`
config; `CODEX_AUTH_FILE`; the `codex_cli` kind on recorded
interactions. Compatible: no existing key changes meaning.

### Observability

The run records asked/served kind and fallback reason; the metering rows
carry the model; a `[:lagrange, :model_access, :fallback]` telemetry
event per crossing. Alarm: the admin home page lists a kind unavailable
for more than an hour.

### Second and third step

Axonn binds `fast` to a Codex model and sets a Claude↔Codex fallback per
tier; an admin control for the fallback; OpenAI on the `:api` backend.

### Grounding

`packages/lagrange_model_access/lib/lagrange/model_access/{cli.ex,cli/args.ex,cli/env.ex,cli/events.ex,cli/invoke.ex,catalog.ex,tier.ex}`;
the 2026-12-01 probe above.

## Evidence

Measured 2026-12-01 on the operator's Mac: `codex-cli 0.142.4` signed in
with ChatGPT (`auth.json`: `auth_mode`, `tokens.{id_token,access_token,refresh_token,account_id}`,
`last_refresh`); `codex exec --json` emits `thread.started`,
`turn.started`, `item.*`, `turn.completed`/`turn.failed` and `error`
lines. Every model tried (`gpt-6-luna`, `gpt-6-sol`, `gpt-5.5`,
`gpt-5.2-codex`) was refused `model_not_in_accessible_catalog`; the
current CLI is 0.172.0. Fixtures are recorded on a current CLI.

After `npm i -g @openai/codex@latest` (0.172.0) the same sign-in served
the config's default model: one turn read `thread.started`,
`turn.started`, `item.completed` `agent_message`, `item.started` and
`item.completed` `command_execution` (`command`, `aggregated_output`,
`exit_code`, `status`), a final `agent_message` and `turn.completed` with
`usage: {input_tokens, cached_input_tokens, cache_write_input_tokens,
output_tokens, reasoning_output_tokens}`. The turn also read the host
user's `~/.codex` instruction files, which D3's private `CODEX_HOME`
keeps out. A client older than the plan's catalog is refused every
model, so the kind's version check (Risks) is load-bearing.

## Reuse record

- `Lagrange.ModelAccess.Cli.Launch` (confinement, home, muontrap): adopted as is.
- `Lagrange.ModelAccess.Cli.Stream` port loop and `Cli.Events.split_lines/1`, `acknowledge/2`: adopted; only line parsing is per kind.
- `Lagrange.ModelAccess.Cli.Invoke.invoke_metered/5`: adopted; the fallback is added there.
- `schedule-coder-turns-across-credentials`'s planned `codex_cli` kind: not built yet; this change writes the reader it will adopt.
- `Lagrange.ModelAccess.Cli.Redact`: adopted, gains the sign-in tokens.
- `Lagrange.ModelAccess.Backend.unavailable/3`: adopted for `:unauthenticated` and `:unsupported_version`.
- `Lagrange.Loop.Agent` kinds: not adopted; the engine must not depend on the loop package (C above).
- `codex app-server` (JSON-RPC): not adopted; `exec --json` is one turn per process like `claude -p`, which the shared port loop already drives.
