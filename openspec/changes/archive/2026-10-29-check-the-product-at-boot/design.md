## Context

`Declaration.load!/0` (`packages/lagrange_platform/lib/lagrange/product/declaration.ex:27-44`)
is read on first use by mail, billing, metering and inbound webhooks.
`boot!/0` (`platform_application.ex:15-19`) already runs Tracing setup and the
model guard before the tree starts. `product_name/0` (`platform_config.ex:33`)
defaults to `"Lagrange"`; mail reads `identity().name` instead.

## Goals / Non-Goals

**Goals:** fail at boot, not at a customer's first action; one visible name.

**Non-Goals:** a route check, a config schema, removing `product_name:`.

## Decisions

- **Checks are a list, not a validator module.** `boot!/0` folds
  `[&product_declared/1 | extension_checks]` over the declaration and raises
  once with every failure. The extension contract adds to that list; nothing
  else changes when it lands. Alternative: a dedicated validator behaviour
  now. Rejected: one caller, no second check yet.
- **Raise at boot.** Refusing to start harms no person: no request has been
  accepted. Booting and failing a customer's signup mail does.
- **`product_name/0` falls back to the identity name at run time.**
  `auth_overrides.ex:125` reads it with `compile_env`, so there the fallback
  is the configured value or the identity name read when the module
  compiles; a product that relies on the fallback gets the declared name
  after a recompile.
- **The guard moves into `children/3`.** Every product writes workspaces; a
  host without git fails at the first write today. A product child with the
  guard's id is dropped, because two children with one id stop the
  supervisor from starting.

## Reuse record

- `Lagrange.Product.Declaration.load!/0`: reused as the loader.
- `Lagrange.Platform.Application.boot!/0`: reused as the place checks run.
- `Lagrange.Storage.Repository.Guard`: reused unchanged, moved into the shared children.
- `Spark.Dsl.Verifier` on `Lagrange.Product`: already refuses an invalid
  declaration at compile time; not reusable for an unset config key.

## Enforcement

The boot raises. Scenarios FR-068/S1-S3 and FR-069/S1-S2 are graded by tests
keyed to them in `lagrange_model_access` and `lagrange_platform`.

## Risks / Trade-offs

- [A test env with no product] → Lagrange's own test config sets
  `FixtureProduct`; a product test suite sets its own (`register-the-product`).
- [The guard refuses a host without git in a product that never writes a
  workspace] → none today; the guard's message names the fix.

## Migration Plan

axonn deletes its own guard child (`apps/axonn/lib/axonn/application.ex:74`)
in the pin bump that takes this change (`rely-on-the-shared-boot-check`).
Until it does, `children/3` drops the duplicate (FR-068/S5), so the pin bump
and the deletion need not land in one commit. Rollback: reverting the pin
restores lazy loading; no stored data changes.
