# Models

## Pin full model ids

```elixir
config :lagrange_model_access, Lagrange.ModelAccess.Pins,
  model: "claude-sonnet-5-6",
  effort: "medium",
  fallback_model: "claude-opus-5-6"
```

- `Lagrange.ModelAccess.Pins.selection/1` raises `ArgumentError` for an alias
  (`opus`, `sonnet`, `default`): the CLI's meaning for one moves with
  upgrades. A provider's own id from `Catalog.provider_ids/0` is accepted.
- A per-call option of the same name wins, even when it is `nil`.
- A fallback equal to the model is dropped.

## The catalog decides what a tier may bind

- `Lagrange.ModelAccess.Catalog` lists the models, the providers that carry
  each and the efforts each accepts. Adding a model is a reviewed change to
  its `@models`, not configuration.
- Ask `Catalog.check(model, provider)` before binding: it answers `:ok` or
  `{:error, reason}` (`:unknown_model`, `:provider_does_not_carry`,
  `:no_tools`, `:provider_not_configured`).
- Tiers order `fast < balanced < reasoning`; efforts order
  `low < medium < high < xhigh < max`. Compare with `Catalog.tier_rank/1`
  and `Catalog.effort_rank/1`, never by string.
- `Lagrange.ModelAccess.Providers.configured?/1` says whether this host can
  reach `:bedrock` or `:vertex`; `:anthropic` is always configured.

## Tiers, plan caps and image models are versioned

`Tier`, `PlanCap` and `ImageModel` are platform-wide, operator-only rows.
`publish_*` writes the next version; nothing updates or deletes one.

```elixir
{:ok, _tier} =
  Lagrange.ModelAccess.publish_tier(
    %{
      name: :balanced,
      model: "claude-sonnet-5-6",
      provider: :anthropic,
      note: "Sonnet for balanced work",
      author_id: operator.id
    },
    actor: operator
  )

{:ok, current} = Lagrange.ModelAccess.current_tiers(actor: operator)
```

- The actor must be an operator who configures agents. A tenant scope is
  refused. `note` and `author_id` are required.
- `publish_tier` refuses a binding the catalog refuses, naming why.
- Roll back with `Lagrange.ModelAccess.EngineModels.rollback(old, note, opts)`,
  which republishes `old` and records `rolled_back_from`.
- A tier with no row keeps its shipped binding. Do not seed tier rows.
- `Lagrange.ModelAccess.Seed.run/0` writes the shipped plan caps and image
  prices and keeps anything an operator published. It is safe on every
  deploy.

## Two bounds, never one for the other

```elixir
config :lagrange_model_access, Lagrange.ModelAccess.Bounds,
  no_output_deadline_ms: 600_000,
  stage_ceiling_ms: [coder: 28_800_000]
```

- `Bounds.no_output_deadline_ms/0` is silence: it resets on output and
  belongs to the driver.
- `Bounds.stage_ceiling_ms/1` is wall clock per role and belongs to the
  dispatcher. Raise it, not the silence deadline, for a bigger build.
- `stage_ceiling_ms/1` raises for a role not in `Lagrange.Engine.Role`.
