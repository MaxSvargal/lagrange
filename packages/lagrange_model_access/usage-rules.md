# lagrange_model_access usage rules

How a Lagrange platform reaches a model provider and on whose credential:
the engine's harness and models ports over the local agent CLI, a
tenant's own provider key, the model pins and tier bindings, and image
generation.

## Bind the ports, never call a model yourself

```elixir
config :lagrange_engine, Lagrange.Engine,
  harness: Lagrange.ModelAccess.EngineHarness,
  models: Lagrange.ModelAccess.EngineModels
```

- Every agent invocation goes through the engine, which reaches the model
  through these two ports. Never launch the CLI or call a provider's HTTP
  API from product code: an agent's loop runs only in the delegated CLI
  (`:delegated_cli`) or the platform's loop (`:api`), and a call outside
  the ports is neither confined nor metered. A single
  generation call with no loop (an image) goes through
  `Lagrange.ModelAccess.Images`.
- The delegated driver defaults to `Lagrange.ModelAccess.Cli`. A host that
  sets `delegated_driver: nil` does not boot. Never do it to "turn models
  off"; bind a test double in tests instead.
- Start `Lagrange.ModelAccess.Supervisor` after `Lagrange.Platform.Supervisor`
  and `Lagrange.Engine.Supervisor`.
- Check a release before it starts with
  `bin/<release> eval 'Lagrange.Platform.Application.doctor!()'`, or
  `mix lagrange.doctor` in a checkout; both run every boot check
  (`platform/FR-073`).

## Configuration

- `config :lagrange_model_access, ash_domains: [Lagrange.ModelAccess]`.
- `config :lagrange_model_access, Lagrange.ModelAccess, pubsub:, task_supervisor:`
  default to the platform's (`Lagrange.Platform.Config`).
- `config :lagrange_model_access, Lagrange.ModelAccess.Pins`: `model`, `effort`,
  `fallback_model`. Full model ids only.
- `config :lagrange_model_access, Lagrange.ModelAccess.Backend.DelegatedCli`:
  `interrupt_grace_ms`, `exit_grace_ms`, `command`, `cgroup_base`, and the
  compile-time `dev_credential_env` and `permit_extra_subpaths`.
- `config :lagrange_model_access, Lagrange.ModelAccess.Bounds`:
  `no_output_deadline_ms`, `stage_ceiling_ms: [role: ms]`.
- `config :lagrange_engine, Lagrange.Engine.Roles.Model`: `delegated_driver` (default `Lagrange.ModelAccess.Cli`), and
  the compile-time `operator_credential_env`, the credential names a launch
  forwards. Never list `ANTHROPIC_API_KEY` there.
- `config :lagrange_model_access, Lagrange.ModelAccess.Api`: `api_key` (the
  platform's), `provider`, `req_options`. Absent a key, an `:api` tier is
  unavailable.
- `OPENAI_COMPATIBLE_USD_PER_MTOK="<input>,<output>"` prices a model the
  catalog does not. Unset, its calls are estimated at the catalog's highest
  prices: each emits an event `Lagrange.ModelAccess.Catalog.events/0` lists,
  and the first per model on a node logs a warning.
- `config :lagrange_model_access, Lagrange.ModelAccess.Images.Gemini, api_key:`.
  Absent, image generation is off and `Images.configured?/0` is `false`.
- `config :lagrange_model_access, Lagrange.ModelAccess.Transcription.OpenAI, api_key:`.
  Absent, transcription is unavailable: `Transcription.OpenAI.configured?/0` is
  `false`. `Transcription.OpenAI.provider/0` and `Transcription.OpenAI.opts/0`
  are the provider and the options a call takes.

- `SANDBOX_CREDENTIAL_KEY` reaches `AshSandbox.EncryptedSecret` through the
  name table, and a suite's key is the extension's; a product writes no
  `config :ash_sandbox` line.

Read settings through `Lagrange.ModelAccess.Config.of/1`, never
`Application.get_env/3` in a new module.

Confine a host program with `Lagrange.ModelAccess.Cli.Launch.confine/3`, never
`ExSandbox.Hardening.Confinement` in a product (`platform/FR-133`).

## Credentials

- A tenant's key is an `Lagrange.ModelAccess.Credential`, written through the
  domain with `scope:`. Retire it (`revoke_credential`,
  `expire_credential`); never destroy the row.
- Never `inspect/1` or log a credential changeset: the secret is
  redacted on the record, not in a changeset in flight.

## Sub-rules

- `lagrange_model_access:engine_ports`: the two ports, the driver behaviour,
  launching and metering.
- `lagrange_model_access:credentials`: tenant keys, funding and credential
  problems.
- `lagrange_model_access:models`: the catalog, pins, tiers, plan caps and
  bounds.
- `lagrange_model_access:images`: generating and editing images.
