## Why

Igniter is already the install path. `mix igniter.new my_product --install
lagrange_platform` writes a starter product, and `lagrange_payments`,
`lagrange_ai` and `lagrange_gen` ship Igniter tasks. Two gaps remain:

- The extensions of `add-the-extension-contract` have no installer.
  Adding billing, storage, the admin kit or hosting to a product is a hand
  edit across the product declaration, config, router and migrations, and a
  missed step shows only at boot.
- `lagrange_gen`'s installer is `mix lagrange.install`, so `mix
  igniter.install lagrange_gen` looks for `lagrange_gen.install` and finds
  nothing.

`lagrange_platform.install` replaces `mix.exs`, the config and
`test_helper.exs` from `priv/templates/starter`, so it only works on a new
project.

Depends on: `add-the-extension-contract`, `split-the-platform-package`.

## What Changes

- Each extension package ships `<package>.install`. It adds the extension
  to the product's `extensions` section, writes its `config_keys/0` with
  defaults to `config/runtime.exs`, adds `lagrange_routes/0` to the router
  when it is absent, and copies nothing the package can derive.
- Each installer is idempotent: a second run changes nothing.
- `lagrange_gen.install` is the installer's name, and `lagrange.install`
  stays as an alias for one pin.
- `lagrange_kernel.install` (today `lagrange_platform.install`) edits an existing project with Igniter's
  codemods for `mix.exs` and config instead of replacing those files. The
  EEx templates stay for files the project does not have.

## Non-Goals

- Upgraders for pin bumps. That is `upgrade-a-product-pin`.
- Installers for libraries (browser, media, canvas, fonts, site). They
  have no product wiring.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-074`, an extension installs in one
  idempotent command.

## Impact

One `install` task per extension package, `lagrange_gen`'s task rename, and
`lagrange_kernel.install`.

## Consumers

- axonn: installs hosting with it (`register-hosting-as-an-extension`).
- Reelsberry: installs storage and model access with it
  (`register-the-product`).

Cost: one Igniter task per extension. Escape hatch: the hand edits still
work; the installer only writes what is missing.
