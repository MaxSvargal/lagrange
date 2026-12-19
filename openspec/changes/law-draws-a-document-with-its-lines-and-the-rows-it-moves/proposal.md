## Why

The owner (2026-12-19): "If the platform's tasks need closing, close them."
Three Resher tasks wait for this draft: change 18 task 4.7 (SCR-048), change
17 task 5.4 (SCR-056) and change 19 task 4.7. They declare the laws of a
posted document on probe documents, and the laws hold for any posting
engine:

- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/action_laws.ex:33`
  and `relation_laws.ex:62` draw the row with `Generator.row/2`, which has
  no `has_many` children: a document is drawn without lines, so its post
  moves nothing.
- `relation_laws.ex:91` compares `TenantRows.resources([resource,
  Info.domain(resource)])`: the rows of the document's own domain, never
  the ledger rows of another domain.
- `action_laws.ex:117` evaluates the `inverse` measure with
  `Ash.Expr.eval/2` on the in-memory row: an aggregate over the ledger is
  not loaded, both sides read `{:unmeasured, _}` and compare equal.

## What Changes

- **`verification/FR-10454`: the laws draw a document with its lines,
  compare the rows of the domains it moves (declared by `on:` or reached
  through its relationships), read the measure through the data layer, and
  fail a declared `on:` that no draw moved.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: verification/FR-10454 (added).

## Non-Goals

- A product sample hook (`sample {Module, :fun}`, SCR-048 (a)): a product
  that must build its lines itself has the configured generator of
  `Given.seed/4` for the line resource.
- A measure given as `{Module, :fun}` (SCR-048 (c)): loading the
  calculations and aggregates the expression names reads the same value.
- Tracing writes at run time (telemetry): `on:` names the domain, and
  relationships give the default.

## Metric

- Laws of a probe document whose engine posts nothing that fail: 0 of 4
  now, 4 of 4 after.

## Impact

- `packages/lagrange_resource/lib/lagrange/resource/invariants.ex`,
  `invariants/law.ex`, `verification.ex`: the option `on:`.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/`:
  `generator.ex`, `given.ex`, `tenant_rows.ex`, `action_laws.ex`,
  `relation_laws.ex`.
- `packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs`:
  the scenarios.
- Products whose laws name a resource with required `has_many` children now
  draw those children; a law that held only because nothing moved may turn
  red on the next pin.

## Consumers

- `packages/lagrange_resource/test_kit/lagrange/test_kit/laws.ex`: every product law
  run through LagrangeTestKit.Laws.assert_laws/2; a law of a
  resource with required `has_many` children draws them, and `on:` is open to it.
  - Cost: a law that held only on an empty document may turn red on the pin raise.
  - Escape hatch: `on:` defaults to none; a red law is a finding of the engine.
- Resher: change 18 task 4.7 (ResherTest.StockProbe), change 17 task 5.4
  (ResherTest.LedgersProbe.Operation) and change 19 task 4.7
  (ResherTest.SettlementsProbe) declare their laws with `on:` naming the
  ledger domains, on the pin raise that brings this change.
  - Cost: every product law of a resource with required `has_many` children
    now draws them; a law that held only on an empty document may turn red.
  - Escape hatch: none needed for the option, which defaults to none; a red
    law is a finding of the product's engine.
- Generic: any product whose posted documents write a ledger in another domain gets the same laws, with no product name in the kit.
