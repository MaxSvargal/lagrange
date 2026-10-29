## Why

`lagrange_kernel` is the lowest product layer, yet
`Lagrange.Platform.Application` and `Lagrange.Platform.Config` name engine,
model access, storage, billing and observability modules. The ops check
`PackageNamesItsDependenciesTest` (`platform/FR-067`) is red on main
because of them. The kernel also keeps its own config keys under
`:lagrange_platform`, so a starter product built without the compatibility
package warns that `:lagrange_platform` is not available. And the kernel's
DSL options count is 18, two over the package surface's ceiling of 16.

Depends on: `split-the-platform-package`, `add-the-extension-contract`,
`expire-deprecations-in-the-gate`.

## What Changes

- **BREAKING** The kernel learns about every package above it only through
  the extension contract. A package lists its extensions in its own
  application env, `lagrange_extensions: [always: [...], default: [...]]`.
  The `default:` ones, sorted by application, are what a product with no
  `extensions` section runs. The `always:` ones run unregistered next to
  the kernel's own services.
- New optional extension callbacks: `boot/0`, which runs once the boot
  checks pass, and `running/0`, the stages a drain waits for. An
  extension's `children/1` gets its registered `options:` plus `oban:`.
- `Lagrange.Engine.Kernel` contributes:
  - tracing,
  - the flow-queue check,
  - the resume of interrupted steps,
  - the drain's running stages.

  `Lagrange.Observability.Kernel` contributes the observability supervisor.
  `Lagrange.Storage.Extension` contributes the repository guard, which now
  runs as a boot check instead of a child.
- **BREAKING** The boot checks an extension contributes carry the
  extension's name, for example `Lagrange.Engine.Kernel.stop_grace`.
- **BREAKING** The kernel's config keys move from `config :lagrange_platform`
  to `config :lagrange_kernel`, and its resources take
  `otp_app: :lagrange_kernel`. Until 2026-12-31:
  - an old key is still read;
  - the boot logs one warning that names every old key it found;
  - the old keys are copied into the kernel's env for libraries that read
    it directly.
- **BREAKING** The `passkey` strategy no longer takes `sign_in_action_name`
  or `user_verification`. The action is always `sign_in_with_<name>`.
  `relying_party` sets the verification: `:required` for `:admin`,
  `:preferred` for `:studio`. The kernel's DSL options drop from 18 to 16.

## Non-Goals

- Moving `Lagrange.Platform.Ports.*` or the product DSL's `extensions`
  `options:`. Hosting reads that option for its port.
- An Igniter upgrade step for the key move. The fallback and the boot
  warning already cover one pin, and each product's config is two lines.
- Changing the compatibility `lagrange_platform` package, billing's
  resources (`otp_app :lagrange_platform`), or the migration app lists.
- The maintenance pass (`run-a-maintenance-pass`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`:
  - `platform/FR-068` reads the product under `config :lagrange_kernel`;
    an old `:lagrange_platform` key boots with one warning; the storage
    guard runs as a boot check.
  - `platform/FR-072`: the installed packages' application env names the
    default and the always-running extensions.

## Impact

Affected code:
- `packages/lagrange_kernel`: `platform_application.ex`,
  `platform_config.ex`, the passkey DSL, `platform_kernel.ex`, the config
  key reads, the starter templates.
- `packages/lagrange_resource`: `Lagrange.Config` falls back from the
  kernel's app to `:lagrange_platform`, and the extension behaviour.
- The extension modules of engine, observability, storage, billing and
  model access, and their `mix.exs` application env.
- Every package's test config.
- The CHANGELOGs of kernel, resource, engine, observability, storage,
  billing, model access, web kit, admin kit and hosting.

## Consumers

- axonn: `apps/axonn/lib/axonn/application.ex` starts
  `Lagrange.Platform.Application.children/3` and sets
  `config :lagrange_platform` keys that it moves to `:lagrange_kernel`.
- Reelsberry: boots the same children, and moves the same keys at its next
  pin.

Cost: two optional callbacks on `Lagrange.Extension`; one application-env
key per extension package; two kernel extension modules
(`Lagrange.Engine.Kernel` already existed, `Lagrange.Observability.Kernel`
is new); one deprecated fallback that expires 2026-12-31.
Escape hatch: a product's `extensions` section still names exactly what it
runs, and `children/3` still takes `oban:` and `otp_app:`.
