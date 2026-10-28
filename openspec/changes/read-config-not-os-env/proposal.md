## Why

A few framework modules read OS environment variables while a release
serves, so a product must export variables by the framework's names rather
than map its own in `config/runtime.exs`, the Elixir library norm:
`IDENTITY_BASE_URL` (`accounts/identity_url.ex:38`), `IDENTITY_FROM`
(`mailer/identity.ex:44`) and `METERING_DEIDENTIFICATION_KEY`
(`metering/changes/deidentify_tenant_records.ex:133`, a secret read with
`fetch_env!` mid-action). The env-read gate cannot show this: it counts
only `Application.*` calls (`package_surface.ex:24,311-333`), missing the
122 `Lagrange.Config` reads in 102 lib files and every `System.get_env`.
One key a product must set, `Lagrange.Billing.Rates, rates:`, sits on an
internal-tier module (`billing/rates.ex`).

Depends on: `check-the-product-at-boot` (the metering key's boot check joins its list).

## What Changes

- The three runtime reads become config keys under
  `config :lagrange_platform`; a product maps its env in `runtime.exs`.
- `package_surface` counts `Lagrange.Config` reads as config reads and
  reports each OS-env read in a package's `lib/` that is not on an allowed
  list. The list holds tooling and tenant-app code: `lib/mix/**`, release
  tasks run by `eval`, the test kit, the CLI child-env passthrough
  (`model_access/cli/env.ex`), the `PATH` lookup, `lagrange_app/env.ex` and
  `lagrange_ai` (it runs inside generated apps).
- `rates:` moves to `config :lagrange_platform, Lagrange.Billing`;
  `Lagrange.Billing.Rates` reads both keys for one pin.
- Baselines are rewritten with the new counts.

## Non-Goals

- Renaming any env var (`own-names-by-their-reader`).
- A config schema or validation of values.
- Changing `lagrange_ai`'s `AXONN_AI_*` reads: deployed generated apps carry
  them (frozen generated-app contract).
- Making `package_surface` blocking.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-070` (a serving release reads config, not OS env).
- `testing`: adds `testing/FR-291` (the surface gate counts config and OS-env reads).

## Impact

The three modules above, `billing/rates.ex`, `gatehouse/package_surface.ex`
and every package's `surface.baseline`. axonn maps the three variables and
moves `rates:` in `adopt-the-framework-names-and-config-keys`.

## Consumers

- axonn: `config/runtime.exs` already exports `IDENTITY_*` and sets `Lagrange.Billing.Rates` at line 378.
- Reelsberry: `config/runtime.exs` maps its own `REELSBERRY_*` variables and needs the same keys.

Cost: three config keys, one reader each.
Escape hatch: a product reads any env var it likes in its own `runtime.exs`.
