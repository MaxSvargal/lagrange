# Product declaration

A release serves one product, a module that `use`s `Lagrange.Product` and is
named by `config :lagrange_kernel, product: MyApp.Product`.

```elixir
defmodule MyApp.Product do
  use Lagrange.Product

  identity do
    name("My App")
    theme(:my_app)
    currency(:usd)
  end

  billing do
    payments(LagrangePayments.Providers.Stripe)
  end

  notifications do
    subject(:report_ready, sender: MyApp.Senders.ReportReady, default: true)
  end

  guidance do
    kind(:onboarding)
  end

  meters do
    meter(:input_tokens, unit: :token)
    meter(:storage, unit: :megabyte)
  end

  inbound do
    source(:telegram, verifier: MyApp.Inbound.Telegram)
  end

  capabilities do
    capability(:app_hosting)
  end
end
```

- `identity` needs `name` and `currency`. `billing`'s `payments` names an
  `LagrangePayments.Provider`; left out, billing takes the first provider offered in the currency. `engine`
  names `pipelines` and `event_sinks`, and `tenancy` names `participants`. `home` is where a person lands after picking,
  joining or creating an organization (default `"/"`).
- A meter's unit is one of `Lagrange.Product.units/0` (`:token`, `:request`,
  `:megabyte`).
- Never declare a subject or guidance kind the platform owns
  (`Lagrange.Product.platform_subjects/0`, such as `:member_joined`).
- Declare each subject, kind, meter and source once. A duplicate, an
  unknown unit, a platform-owned name or a module that does not exist fails
  the product's compilation.
- A source's `verifier` implements `Lagrange.Webhooks.Inbound`.

## Read it through `Declaration`

```elixir
Lagrange.Product.Declaration.meters()
Lagrange.Product.Declaration.sender(:report_ready)
```

- Platform code reads the declaration through `Lagrange.Product.Declaration`,
  cached at boot. Never name the product module in platform code.
- `Lagrange.Product.Info` reads a given product module; use it in tooling and
  tests, not in a request path.

## Setup

`Lagrange.Platform.Release.steps/0` runs in a product's release;
`Lagrange.Platform.Release.migrate/0` is its migrate step. A migration marked
`@contraction true` that refuses on data names its moves in `@moves [Module]`,
and each move's `report/0` answers `{:ok, line} | {:error, line}`.
