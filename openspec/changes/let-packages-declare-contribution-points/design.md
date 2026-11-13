## Context

`Lagrange.Extension` is a behaviour with a fixed callback list. A product registers extensions in its declaration, and the loader gathers values by callback. That works for what every package needs to do to a product and does not scale to what one package lets another do. `LagrangeApp.Port` resolves one module for a name, with a test stub.

## Decisions

- **Points and contributions are modules with a persisted attribute.** `use Lagrange.Contribution.Point` stores `{name, behaviour}` and `use Lagrange.Contribution` stores `{to, order}` in module metadata, read back without compiling anything again. Alternative: a registry file per package. A file is a second place to forget.
- **Collected from loaded applications, once.** `for/1` walks `Application.loaded_applications/0`, reads each application's module list and keeps modules that carry the attribute, then caches the result in `:persistent_term` keyed by the loaded-application set. It reads no application env. Alternative: compile-time collection in the product. That breaks when a dependency is added without recompiling the product.
- **The behaviour is checked at compile, the point at boot.** A contribution's `@after_compile` checks it exports the behaviour's callbacks. Whether the point exists depends on which applications are loaded, so it is a boot check and `mix lagrange.contributions --check`.
- **A stable order.** By `order:` (default 0), then module name. A contribution that needs another to come first says so with `order:`; there is no dependency graph.
- **The modules live in `lagrange_resource`, the check and the task in `lagrange_kernel`.** `Lagrange.Extension` lives in `lagrange_resource`, which `lagrange_kernel` depends on, so a point declared in the lowest package can be found by every package above it. The kernel registers the boot check and ships the mix task, as it does for its other checks and tasks.
- **A boot check, not an Extension callback.** The check registers through the existing `boot_checks/0` of the kernel extension, so `Lagrange.Extension` gains nothing.

## Reuse record

- `Lagrange.Extension` `boot_checks/0` (`platform/FR-072`): where the point check runs.
- `LagrangeApp.Port` (`testing/FR-056`): a different meaning, the reason for the name "contribution".
- `Gatehouse.Registries` (`registries/`): lists named things at gate time from source; this lists modules at run time from loaded applications, and the two do not share data.
- `Application.loaded_applications/0` and `:application.get_key(app, :modules)`: the module list.
- `let-extensions-contribute-routes-and-setup`: adds six extension callbacks; none of them is replaced, and a point could replace a future callback of the same kind.
- Considered and rejected: Elixir protocols (consolidation fixes the set at compile time of the protocol's owner and cannot enumerate implementations by name), `Application.get_env` lists (the status quo).

## Enforcement

The compile check, the boot check and `mix lagrange.contributions --check` (run in a product's precommit by its choice).

## Risks / Trade-offs

- **Scanning module lists costs boot time.** It runs once and is cached; the measure belongs in the first task's report as `MEASURED <date>`.
- **A contribution in a test-only module.** It counts when its application is loaded; tests that want a bare point load none.

## Open Questions

- Should `for/1` be callable at compile time of another module? Not here: the set is a run-time fact.
