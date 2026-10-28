## Why

The framework's identity and metering modules already read config keys:
`config :lagrange_platform, identity_base_url:` (`accounts/identity_url.ex:25-39`),
`identity_from:` (`mailer/identity.ex:33-50`) and
`Lagrange.Metering.Changes.DeidentifyTenantRecords, key:`
(`metering/changes/deidentify_tenant_records.ex:122-140`). The
`System.get_env` calls in those files sit in the text of their raise
messages, as examples for `runtime.exs`. Two defects remain. The three keys
are checked lazily: an unset identity key raises on a customer's first
mail, and an unset deidentification key raises halfway through a tenant
deletion. The env-read gate cannot show either problem or any future
runtime OS-env read: it counts only `Application.*` calls
(`package_surface.ex:24,311-333`), missing the 122 `Lagrange.Config` reads
in 102 lib files and every `System.get_env` and `Lagrange.Env.get`. One key
a product must set, `Lagrange.Billing.Rates, rates:`, sits on an
internal-tier module (`billing/rates.ex:3,17`).

Depends on: `check-the-product-at-boot` (the metering key's boot check joins its list).

## What Changes

- `boot!/0` checks the three keys (`identity_base_url`, `identity_from`,
  the deidentification `key:` of at least 32 bytes) and raises once naming
  every missing or invalid key. No reader changes: they already read config.
- `package_surface` counts `Lagrange.Config` reads as config reads and
  reports each OS-env read in a package's `lib/` that is not on an allowed
  list. The list holds tooling and tenant-app code: `lib/mix/**`, release
  tasks run by `eval`, the test kit, the CLI child-env passthrough
  (`model_access/cli/env.ex`), the `PATH` lookup, `lagrange_app/env.ex` and
  `lagrange_ai` (it runs inside generated apps). Named entries:
  `engine/executor/recording/secrets.ex` (reads values only to redact them),
  `model_access/credentials/env.ex` (the default `Credentials` provider,
  which feeds the CLI child env), `model_access/cli/stream.ex` (test build
  only), `platform/platform_release_database.ex` (release `eval`),
  `storage/repository/availability.ex` (`PATH`) and
  `test_kit/examples/formatter.ex`.
- `rates:` moves to `config :lagrange_platform, Lagrange.Billing`;
  `Lagrange.Billing.Rates` reads both keys for one pin. When both are set,
  the new key wins and the boot logs one warning naming the old key.
- Baselines are rewritten with the new counts.

## Non-Goals

- An OS-env fallback in the identity or metering readers: none is read today.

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

`platform_application.ex` (boot checks), `billing/rates.ex`, `gatehouse/package_surface.ex`
and every package's `surface.baseline`. axonn moves `rates:` in `adopt-the-framework-names-and-config-keys`.

## Consumers

- axonn: `config/runtime.exs` already maps `IDENTITY_*` and `METERING_DEIDENTIFICATION_KEY` to the keys (lines 80-82, 289-328) and sets `Lagrange.Billing.Rates` at line 378; only `rates:` moves.
- Reelsberry: `config/runtime.exs` maps its own `REELSBERRY_*` variables and needs the same keys.

Cost: three boot checks and one moved key.
Escape hatch: a product reads any env var it likes in its own `runtime.exs`.
