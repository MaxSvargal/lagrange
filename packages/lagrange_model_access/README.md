# lagrange_model_access

How a Lagrange platform reaches a model provider, and on whose credential.
It implements the engine's two model ports over two backend kinds, and
holds the one part that needs durable, policy-guarded storage: a tenant's
provider credential.

An agent's loop (conversation, tools, file edits) runs in one of two
places, bound per tier:

- `:delegated_cli`: the locally installed agent CLI runs the loop, on the
  platform's OAuth credential.
- `:api`: the platform runs the loop over the provider's Messages API
  (`Lagrange.ModelAccess.Api`), with each tool command confined as the CLI's
  child is. An organization's own API key always runs here.

Both meter to one ledger. A single generation call with no loop, such as an
image from `Lagrange.ModelAccess.Images`, goes to a provider over HTTP as a
platform tool.

## What it provides

- `Lagrange.ModelAccess`: the Ash domain. `Credential` (a tenant's own
  provider key), `Tier` (a tier's binding to a model and provider),
  `PlanCap` (a plan's highest tier, effort and budgets) and `ImageModel`
  (the image catalogue), plus `credential_problem/2`.
- `Lagrange.ModelAccess.EngineHarness` and `Lagrange.ModelAccess.EngineModels`:
  the engine's `Lagrange.Engine.Harness` and `Lagrange.Engine.Models` ports.
- `Lagrange.ModelAccess.Cli` and `Lagrange.ModelAccess.Api`: the two drivers,
  each an `Lagrange.ModelAccess.Cli.Driver`. `Lagrange.ModelAccess.Cli.Invoke`
  picks the one the tier binds, launches and meters the call.
- `Lagrange.ModelAccess.Backend`: every way out to a provider, where its loop
  runs and what it guarantees.
- `Lagrange.ModelAccess.Catalog`, `Lagrange.ModelAccess.Pins`,
  `Lagrange.ModelAccess.Bounds` and `Lagrange.ModelAccess.Providers`: the models a
  tier may bind to, the model every launch names, the silence deadline and
  stage ceilings, and the providers a tier runs on.
- `Lagrange.ModelAccess.Images`: generated images, metered and stored as the
  project's assets.
- `Lagrange.ModelAccess.Supervisor` and `Lagrange.ModelAccess.Config`: the
  package's processes and its configuration reader.

Its host roles, `agent_cli` (the pinned agent CLI under `/opt/<product>`)
and `media_programs` (ffmpeg), run when the product registers
`Lagrange.ModelAccess.Extension` (`deployment/FR-095`).

It depends on `lagrange_engine`, `lagrange_platform` and `lagrange_resource`, and on
no umbrella app.

## Adding it to a product

```elixir
# mix.exs
{:lagrange_model_access, path: "../../packages/lagrange_model_access", env: Mix.env()}
```

```elixir
# config/config.exs
config :lagrange_model_access, ash_domains: [Lagrange.ModelAccess]

config :lagrange_engine, Lagrange.Engine,
  harness: Lagrange.ModelAccess.EngineHarness,
  models: Lagrange.ModelAccess.EngineModels

config :lagrange_engine, Lagrange.Engine.Roles.Model,
  delegated_driver: Lagrange.ModelAccess.Cli,
  operator_credential_env: ["CLAUDE_CODE_OAUTH_TOKEN"]

config :lagrange_model_access, Lagrange.ModelAccess.Api,
  api_key: System.get_env("ANTHROPIC_API_KEY")

config :lagrange_model_access, Lagrange.ModelAccess.Pins,
  model: "claude-sonnet-5-5",
  effort: "medium",
  fallback_model: nil
```

Start `Lagrange.ModelAccess.Supervisor` after the PubSub, Oban,
`Lagrange.Platform.Supervisor` and `Lagrange.Engine.Supervisor`:

```elixir
children = [
  # ...
  Lagrange.Platform.Supervisor,
  Lagrange.Engine.Supervisor,
  Lagrange.ModelAccess.Supervisor
]
```

## Usage

An organization registers its own key, and the next launch of its work
runs on it, on `:api`:

```elixir
{:ok, scope} = Lagrange.Scope.for_tenant(tenant_id, actor: user)

{:ok, _credential} =
  Lagrange.ModelAccess.register_credential(
    %{
      tenant_ref: Lagrange.Scope.tenant_id(scope),
      provider: "anthropic",
      secret: secret,
      funding_source: :tenant
    },
    scope: scope
  )

case Lagrange.ModelAccess.credential_problem(Lagrange.Scope.tenant_id(scope), "anthropic") do
  :ok -> :funded_by_tenant
  :no_credential -> :funded_by_platform
  {:credential_problem, problem} -> {:needs_attention, problem.detail}
end
```

The usage rules (`usage-rules.md` and `usage-rules/`) state how to bind
the ports, hold credentials, pin models and generate images.

## License

MIT. See `LICENSE`.
