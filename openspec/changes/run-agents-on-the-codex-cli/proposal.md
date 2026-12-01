## Why

The operator asked on 2026-12-01 that a product's own agents (the
engine's planner, coder, verifier and the other model roles) run on the
Codex CLI under a ChatGPT sign-in on equal terms with the Claude CLI
under `CLAUDE_CODE_OAUTH_TOKEN`. Today the delegated backend launches
only `claude` (`packages/lagrange_model_access/lib/lagrange/model_access/cli/args.ex`,
`cli/env.ex`): a tier binds only an Anthropic, Bedrock or Vertex model,
and when that subscription is spent or signed out, every run waits.

Decided 2026-12-01 by the operator: the operator chooses the CLI per
tier, and a launch whose chosen CLI is signed out or spent goes to the
other CLI by itself; the ChatGPT sign-in is the `auth.json` that
`codex login` writes on the host, copied into each launch and written
back when the CLI refreshes it. The CLI as found on the operator's
host is in the design's Evidence.

## What Changes

- The delegated backend has two harness kinds, `claude_cli` and
  `codex_cli`. A tier bound to an `:openai` model launches `codex exec`;
  the other providers launch `claude` as today
  (`model-access/FR-078`). The catalog carries the Codex models a ChatGPT
  plan serves (`model-access/FR-028`, modified).
- A Codex launch reaches the engine in the harness's existing event
  shapes: transcript, tool calls, result text, usage and the funding
  line, so the stage readers, the transcript and metering read it
  unchanged (`model-access/FR-078`).
- The ChatGPT sign-in is a host file named by `CODEX_AUTH_FILE`. Each
  launch gets a private copy; a refreshed copy is written back to the
  host file under a lock, so a rotated refresh token is never lost. No
  file, or a file the CLI rejects, is `:unauthenticated` before a slot is
  claimed (`model-access/FR-079`).
- A tier may name a fallback binding on the other kind. A launch whose
  kind is unavailable, or is refused for `:quota` or `:rate_limit`
  before its first tool call, runs on the fallback, and the run records
  both kinds and why (`model-access/FR-080`).
- A Codex child is confined like a Claude child: same storage boundary,
  only the engine's tools and MCP server, no API key and no other
  harness's credential in its environment (`model-access/FR-081`).

## Non-Goals

- The coding loop's coders on Codex. `schedule-coder-turns-across-credentials`
  owns that and can reuse the `codex_cli` reader this change writes; this
  change adds nothing to the loop.
- The `:api` backend on OpenAI's API, or an organization's own OpenAI
  key. Tenant keys stay Anthropic-only.
- Cursor or any third CLI.
- Moving a session across kinds. A fallback starts a fresh session; a
  stage already past its first tool call keeps its existing retry policy.
- Signing the host in. The operator runs `codex login` once per host.
- Admin UI for the fallback binding. It is shipped configuration, as the
  tiers' defaults are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: adds `model-access/FR-078` to `FR-081`; modifies
  `model-access/FR-028` so the catalog holds OpenAI models on the Codex
  harness.

## Impact

- `packages/lagrange_model_access`: a `codex_cli` launch path beside
  today's `claude` one in `Cli.Args`, `Cli.Env`, `Cli.Stream` and
  `Cli.Events`; the auth-file copy and write-back; the catalog's OpenAI
  rows; `Tier`'s `provider` gains `:openai`; the fallback in
  `Cli.Invoke`.
- `packages/lagrange_engine`: `Roles.Model` reads the fallback binding
  and the guard accepts a host with either kind available.
- Hosts: `codex` installed beside `claude` (Ansible host role), and
  `CODEX_AUTH_FILE` in the platform env.
- Products: Axonn binds tiers and sets `CODEX_AUTH_FILE` after the pin
  bump that carries this change (its own change).

## Consumers

- Axonn: `config/prod.exs` binds `operator_credential_env` for the
  delegated CLI that runs its build pipeline's agents today.
- Reelsberry: its pipeline's agents on the same delegated backend, with
  a second subscription to fall back on.

Cost: one harness kind behind `Lagrange.ModelAccess.Cli`, one catalog
provider, one tier attribute value and one optional `fallback:` key per
tier in `Cli.Args` configuration.
Escape hatch: a product that binds no `:openai` tier and names no
fallback runs exactly today's Claude path; a product may still name its
own `delegated_driver:`.
