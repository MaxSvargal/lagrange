## Why

The framework derives tests from declarations in five places, each with
its own entry point and its own home:

- one-winner races per `RequireState` guard
  (`packages/lagrange_resource/test/support/lagrange/resource/test/transitions.ex:1-17`,
  `testing/FR-038`). It sits in `test/support`, so a package reaches it only
  by depending on `lagrange_resource` with `env: Mix.env()`
  (`lagrange_engine/mix.exs:95`); a product has no documented way in;
- port conformance per adapter (`lagrange_engine/lib/lagrange/test_kit/conformance/ports.ex`,
  `verification/FR-037`), compiled only when the dependency is built in
  test;
- tenant isolation over every isolated resource of a domain
  (`lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:1-12`);
- derived surface suites per renderer
  (`lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:4-10`,
  `verification/FR-029`);
- examples companions per action (`verification/FR-001`).

A product author has to know each by name, and the first of them a
product cannot reach at all.

## What Changes

- **The transitions kit moves** from `test/support` into
  `lagrange_resource`'s `test_kit/`, where `take-test-code-out-of-lib`
  puts a package's test code (`testing/FR-928`). Its module name and its
  `use` stay.

## Non-Goals

- A law kit contract, one laws entry point over domains, and a coverage
  ceiling for unwalked declarations. The owner's simplification review
  (2026-11-05) deferred them (design, Deferred).
- Moving or rewriting the port conformance, tenant isolation, surface or
  examples kits. They keep their homes and entry points.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1012` (the transitions kit ships with
  `lagrange_resource`).

## Impact

`lagrange_resource` ships the transitions kit in `test_kit/`, compiled in
test only. Existing suites are unchanged.

## Consumers

- transitions kit: `packages/lagrange_resource/test/support/lagrange/resource/test/transitions.ex` derives races per guard, but `test/support` is not shipped, so a product cannot reach it.
- RESHER: reaches the transitions kit for its posted documents' guarded actions.

Cost: one kit moved.
Escape hatch: none needed; the kit's `use` is unchanged.
