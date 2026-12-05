## Why

The starter product of `lagrange_kernel.install` calls
`LagrangeTestKit.start_platform(product: MyApp.Product)`
(`packages/lagrange_kernel/priv/templates/starter/test/test_helper.exs:1`)
and sets no `config :lagrange_test_kit, LagrangeTestKit`
(`packages/lagrange_kernel/priv/templates/starter/config/test.exs:1`).
`run-the-platform-domains-under-their-laws` mounts the derived suites from
`start_platform/1` only when that config is set
(`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:513`), because the
first try mounted them in the starter too and every `MyApp.Notes.Note`
example failed with "set config :lagrange_engine, Lagrange.Engine.Test,
glue: <module>" (hotfix laws-1201, 2026-12-01). So a product generated
today gets no domain suite, access matrix or laws for its own domain, and
its first developer writes by hand what the kit could derive.

## What Changes

- The starter template gains a test product for the kit (sandbox through
  `MyApp.DataCase`, a tenant with its scope through `Lagrange.Tenancy`)
  and a `config :lagrange_test_kit, LagrangeTestKit` row naming it, so
  `MyApp.Notes` mounts the domain suite, the access matrix and the laws.
- The starter check (`ops/lib/starter.ex`) then runs those suites in
  `mix test`; a generated domain that fails them fails the check.
- The error for a product with no kit product and no engine glue names
  the config row to add instead of the engine's glue only.

## Consumers

- Lagrange: `packages/lagrange_kernel/priv/templates/starter/**`, `ops/lib/starter.ex`.
- RESHER: none; RESHER is not generated from the starter.

Cost: one support module and one config row in the template, and the
starter check's test time.
Escape hatch: the config row's `derived: false` with a `reason:` turns the
mount off for a generated product that does not want it.

## Impact

Starter template and test kit only. No resource changes.
