## Why

Both product ports hit these on the final pin, and each one is a marked workaround or a wiring
finding in a product:

- `LagrangeTestKit.migration_paths/0` hands a host product the standalone migration, so its suite
  fails with 42P07 on `hosting_projects`. Axonn rejects that path in three test helpers.
- `Lagrange.Product.Wiring` and the test helper upgrader read a `test` alias as text, so an alias
  written as a function gets a finding and a refusal, whatever the function does. Axonn has three
  of them.
- `Lagrange.Product.Runtime` counts only nil and `""` as unset, so a whitespace value satisfies
  `required_in` in production.
- The doctor passed with a 35-byte `SANDBOX_CREDENTIAL_KEY`, and the release then crashed at boot
  in `AshSandbox.EncryptedSecret`.
- `Lagrange.Billing.Payments.offered/1` takes the currency's identity from its argument and the
  provider from the running product, so one call reads two products.
- The upgrader's `move_payments` cannot run: a definition with `identity do payments(...)` no
  longer compiles, and Mix compiles the product before it runs the upgrade task.

## What Changes

- `migration_paths/0` includes the standalone directory only when the product's project resource
  is the standalone one, the same default `Lagrange.Assets.Asset` falls back to.
- `Wiring.no_start?/1` accepts a `test` alias that names a local function handing a literal
  `--no-start` to `Mix.Task.run` or `Mix.Task.rerun`. The upgrader asks it before writing.
- `Lagrange.Product.Runtime` treats a blank value as unset.
- `Lagrange.ModelAccess.Extension` adds a `credential_key` boot check that calls
  `AshSandbox.EncryptedSecret.warm/0`, the call the boot makes.
- `Lagrange.Billing.Payments.provider/0` and `offered/0` take no argument and read currency and
  provider from the running product.
- `move_payments` and its helpers are gone from the upgrader.
- The flush's `when:` reads `lagrange_user_runtime.stat.exists | default(false)`.
- The Molecule run takes `--with ansible-core==<pin>` from `tools.pin`.

## Non-Goals

- A new environment variable or a secret change.
- Doctor checks about removed modules and `packages/lagrange_admin_kit`, which another line owns.

## Impact

`lagrange_test_kit`, `lagrange_kernel`, `lagrange_model_access`, `lagrange_billing` and
`lagrange_host` change. A
single-product release gets the same provider and offer as before.

## Consumers

Axonn can delete the rejection of `/dev/standalone/` from its three test helpers, and its wiring
finding clears with no change. Its one direct call, `Payments.provider(identity)` in a billing
test, becomes `Payments.provider()`. Reelsberry names the standalone project in its config, keeps
those migrations, and changes nothing.
