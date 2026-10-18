# axonn_model_access

How an Axonn platform reaches a model provider, and on whose credential.
It implements the engine's two model ports over two backend kinds, and
holds the one part that needs durable, policy-guarded storage: a tenant's
provider credential.

An agent's loop (conversation, tools, file edits) runs in one of two
places, bound per tier:

- `:delegated_cli`: the locally installed agent CLI runs the loop, on the
  platform's OAuth credential.
- `:api`: the platform runs the loop over the provider's Messages API
  (`Axonn.ModelAccess.Api`), with each tool command confined as the CLI's
  child is. An organization's own API key always runs here.

Both meter to one ledger. A single generation call with no loop, such as an
image from `Axonn.ModelAccess.Images`, goes to a provider over HTTP as a
platform tool.

## What it provides

- `Axonn.ModelAccess`: the Ash domain. `Credential` (a tenant's own
  provider key), `Tier` (a tier's binding to a model and provider),
  `PlanCap` (a plan's highest tier, effort and budgets) and `ImageModel`
  (the image catalogue), plus `credential_problem/2`.
- `Axonn.ModelAccess.EngineHarness` and `Axonn.ModelAccess.EngineModels`:
  the engine's `Axonn.Engine.Harness` and `Axonn.Engine.Models` ports.
- `Axonn.ModelAccess.Cli` and `Axonn.ModelAccess.Api`: the two drivers,
  each an `Axonn.ModelAccess.Cli.Driver`. `Axonn.ModelAccess.Cli.Invoke`
  picks the one the tier binds, launches and meters the call.
- `Axonn.ModelAccess.Backend`: every way out to a provider, where its loop
  runs and what it guarantees.
- `Axonn.ModelAccess.Catalog`, `Axonn.ModelAccess.Pins`,
  `Axonn.ModelAccess.Bounds` and `Axonn.ModelAccess.Providers`: the models a
  tier may bind to, the model every launch names, the silence deadline and
  stage ceilings, and the providers a tier runs on.
- `Axonn.ModelAccess.Images`: generated images, metered and stored as the
  project's assets.
- `Axonn.ModelAccess.Supervisor` and `Axonn.ModelAccess.Config`: the
  package's processes and its configuration reader.

It depends on `axonn_engine`, `axonn_platform` and `axonn_resource`, and on
no umbrella app.

## Adding it to a product

```elixir
# mix.exs
{:axonn_model_access, path: "../../packages/axonn_model_access", env: Mix.env()}
```

```elixir
# config/config.exs
config :axonn_model_access, ash_domains: [Axonn.ModelAccess]

config :axonn_engine, Axonn.Engine,
  harness: Axonn.ModelAccess.EngineHarness,
  models: Axonn.ModelAccess.EngineModels

config :axonn_engine, Axonn.Engine.Roles.Model,
  delegated_driver: Axonn.ModelAccess.Cli,
  operator_credential_env: ["CLAUDE_CODE_OAUTH_TOKEN"]

config :axonn_model_access, Axonn.ModelAccess.Api,
  api_key: System.get_env("ANTHROPIC_API_KEY")

config :axonn_model_access, Axonn.ModelAccess.Pins,
  model: "claude-sonnet-5-5",
  effort: "medium",
  fallback_model: nil
```

Start `Axonn.ModelAccess.Supervisor` after the PubSub, Oban,
`Axonn.Platform.Supervisor` and `Axonn.Engine.Supervisor`:

```elixir
children = [
  # ...
  Axonn.Platform.Supervisor,
  Axonn.Engine.Supervisor,
  Axonn.ModelAccess.Supervisor
]
```

## Usage

An organization registers its own key, and the next launch of its work
runs on it, on `:api`:

```elixir
{:ok, scope} = Axonn.Scope.for_tenant(tenant_id, actor: user)

{:ok, _credential} =
  Axonn.ModelAccess.register_credential(
    %{
      tenant_ref: Axonn.Scope.tenant_id(scope),
      provider: "anthropic",
      secret: secret,
      funding_source: :tenant
    },
    scope: scope
  )

case Axonn.ModelAccess.credential_problem(Axonn.Scope.tenant_id(scope), "anthropic") do
  :ok -> :funded_by_tenant
  :no_credential -> :funded_by_platform
  {:credential_problem, problem} -> {:needs_attention, problem.detail}
end
```

The usage rules (`usage-rules.md` and `usage-rules/`) state how to bind
the ports, hold credentials, pin models and generate images.

## License

MIT. See `LICENSE`.
