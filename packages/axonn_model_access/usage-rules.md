# axonn_model_access usage rules

How an Axonn platform reaches a model provider and on whose credential:
the engine's harness and models ports over the local agent CLI, a
tenant's own provider key, the model pins and tier bindings, and image
generation.

## Bind the ports, never call a model yourself

```elixir
config :axonn_engine, Axonn.Engine,
  harness: Axonn.ModelAccess.EngineHarness,
  models: Axonn.ModelAccess.EngineModels

config :axonn_engine, Axonn.Engine.Roles.Model,
  delegated_driver: Axonn.ModelAccess.Cli
```

- Every agent invocation goes through the engine, which reaches the model
  through these two ports. Never launch the CLI or call a provider's HTTP
  API from product code: an agent's loop runs only in the delegated CLI
  (`:delegated_cli`) or the platform's loop (`:api`), and a call outside
  the ports is neither confined nor metered. A single
  generation call with no loop (an image) goes through
  `Axonn.ModelAccess.Images`.
- A host with no `delegated_driver` does not boot. Never set it to `nil`
  to "turn models off"; bind a test double in tests instead.
- Start `Axonn.ModelAccess.Supervisor` after `Axonn.Platform.Supervisor`
  and `Axonn.Engine.Supervisor`.

## Configuration

- `config :axonn_model_access, ash_domains: [Axonn.ModelAccess]`.
- `config :axonn_model_access, Axonn.ModelAccess, pubsub:, task_supervisor:`
  default to the platform's (`Axonn.Platform.Config`).
- `config :axonn_model_access, Axonn.ModelAccess.Pins`: `model`, `effort`,
  `fallback_model`. Full model ids only.
- `config :axonn_model_access, Axonn.ModelAccess.Backend.DelegatedCli`:
  `interrupt_grace_ms`, `exit_grace_ms`, `command`, `cgroup_base`, and the
  compile-time `dev_credential_env` and `permit_extra_subpaths`.
- `config :axonn_model_access, Axonn.ModelAccess.Bounds`:
  `no_output_deadline_ms`, `stage_ceiling_ms: [role: ms]`.
- `config :axonn_engine, Axonn.Engine.Roles.Model`: `delegated_driver`, and
  the compile-time `operator_credential_env`, the credential names a launch
  forwards. Never list `ANTHROPIC_API_KEY` there.
- `config :axonn_model_access, Axonn.ModelAccess.Api`: `api_key` (the
  platform's), `provider`, `req_options`. Absent a key, an `:api` tier is
  unavailable.
- `config :axonn_model_access, Axonn.ModelAccess.Images.Gemini, api_key:`.
  Absent, image generation is off and `Images.configured?/0` is `false`.

Read settings through `Axonn.ModelAccess.Config.of/1`, never
`Application.get_env/3` in a new module.

## Credentials

- A tenant's key is an `Axonn.ModelAccess.Credential`, written through the
  domain with `scope:`. Retire it (`revoke_credential`,
  `expire_credential`); never destroy the row.
- Never `inspect/1` or log a credential changeset: the secret is
  redacted on the record, not in a changeset in flight.

## Sub-rules

- `axonn_model_access:engine_ports`: the two ports, the driver behaviour,
  launching and metering.
- `axonn_model_access:credentials`: tenant keys, funding and credential
  problems.
- `axonn_model_access:models`: the catalog, pins, tiers, plan caps and
  bounds.
- `axonn_model_access:images`: generating and editing images.
