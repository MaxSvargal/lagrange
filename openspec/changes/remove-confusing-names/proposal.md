## Why

Several names point at the wrong thing. `lagrange_fonts` has no code, and its `LagrangeFonts.*` modules live in `lagrange_site`. `lagrange_platform` holds only deps, and everyone reads it as the platform itself. `lagrange_host` is deploy tooling beside `lagrange_hosting`, which hosts generated apps, and `Lagrange.Host` in kernel makes three. `LagrangeMedia` and `Lagrange.Platform.Ports.*` live in `lagrange_model_access`. Of 109 mix tasks a product uses about ten, and they mix prefixes.

Depends on: landing after the changes that edit these packages, because it is a wide scripted rename.

## What Changes

- **`lagrange_fonts` goes.** `LagrangeFonts.*` becomes `LagrangeSite.Fonts.*`.
- **`lagrange_platform` goes.** Its two dependents name their real deps, or one line each. Its two test files move to `lagrange_storage`. **BREAKING**.
- **`lagrange_host` becomes `lagrange_deploy`.** It matches the `deployment` capability. `LagrangeHost` becomes `LagrangeDeploy`, and the `host.*` tasks keep their names. **BREAKING**.
- **Namespaces follow the package.** `LagrangeMedia` and `Lagrange.Platform.Ports.*` move under `Lagrange.ModelAccess`. `lagrange_test_kit_web`'s public modules, `LagrangeWeb.Journey*` and `LagrangeWeb.Surface.Test*` (9 modules), now sit in web_kit's namespace and move to `LagrangeTestKitWeb.*`. A gate holds the rule.
- **The kernel's `Lagrange.Host` becomes `Lagrange.ProcessUser`.** It reads the uid of the running process (`packages/lagrange_kernel/lib/lagrange/host.ex`, 35 lines) and has nothing to do with either hosting package; 2 modules in other packages call it.
- **Task outliers move.** `effects.check`, `services.outdated`, `lagrange.maintain`, `lagrange.gen.extension`, `lagrange_platform.install` and `lagrange.host.playbook` take consistent names, with an old-name window of one release. `lagrange.install` goes.
- **`mix lagrange` lists what a product uses.** One screen, like `mix phx`.
- **The upgrader renames a package.** A generic step does what Axonn's one-off did.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: the package and namespace rule, package renames in upgrades, and the task listing.

## Impact

- `gatehouse`: the namespace gate (`platform/FR-095`, a step over `Gatehouse.PackageSurface`) and its test `namespace_rule_test.exs`.
- Packages named above, `ops/layers.exs:26,46`, `ops/lib/package_tests.ex:16`, `ops/lib/test_put_env.ex:27`, `ops/baselines/boundary_opt_outs.tsv:15`, `docs/agents/codemap.md:23,31`, `lagrange_engine/config/test_with_platform.exs:3`.
- `lagrange_host`: 367 references in the package, 119 elsewhere, 80 changes. Axonn 164 in 44 files. Reelsberry 1.
- `Lagrange.Product.Upgrade`: a new step.
- Stale `platform/FR-008`.

## Non-Goals

- Renaming the `:lagrange_platform` atom used as an `otp_app` and config fallback (13 uses, `resource/lagrange/config.ex:51,71,89`). It is an identity for stored config, and task 2.3 records it.
- Renaming `web_kit` to match `LagrangeWeb`, or `admin_kit`. `LagrangeWeb` is the Phoenix convention, and the gate lists both as known exceptions.
- Merging `lagrange_app`, `lagrange_ai` or `lagrange_canvas`.
- Renaming archived change text. History stays.

## Consumers

- Axonn: 25 `lagrange_platform` references and 164 `lagrange_host` references.
  Cost: the upgrader rewrites them, and its deploy aliases change.
  Escape hatch: task names stay, and the old name window covers one release.
- Reelsberry: 3 and 1.
  Cost: one upgrade.
  Escape hatch: the same.
