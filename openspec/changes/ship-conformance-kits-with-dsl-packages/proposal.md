## Why

The framework derives tests from declarations in five places, each with
its own entry point and its own home:

- one-winner races per `RequireState` guard
  (`packages/lagrange_resource/test/support/lagrange/resource/test/transitions.ex:1-17`,
  `testing/FR-038`). It sits in `test/support`, so a package reaches it only
  by depending on `lagrange_resource` with `env: Mix.env()`
  (`lagrange_engine/mix.exs:81`); a product has no documented way in;
- port conformance per adapter (`lagrange_engine/lib/lagrange/test_kit/conformance/ports.ex`,
  `verification/FR-037`), compiled only when the dependency is built in
  test;
- tenant isolation over every isolated resource of a domain
  (`lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:1-12`);
- derived surface suites per renderer
  (`lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:4-10`,
  `verification/FR-029`);
- examples companions per action (`verification/FR-001`).

A product author has to know each by name and add one `use` or call per
kit per resource. Nothing says which kits a resource's declarations imply,
so a new `RequireState` guard with no transitions suite goes untested
without a sound. The test form check of `testing/FR-011` lists six forms
and has no way to add a seventh: its scenarios are still in
`ops/baselines/unlinked_scenarios.baseline:761-762`.

Two more kits are proposed now: invariants (`declare-invariants-once`,
`testing/FR-1009`) and screens (`derive-screens-from-declarations`,
`testing/FR-1013`). An accounting product (RESHER) adds its own: every
posted document reposts idempotently, a reversal restores the balance,
history is written, an action refused by policy writes nothing. Without a
contract each is a sixth, seventh, eighth entry point.

## What Changes

- **A law kit contract.** A package that ships a declaration ships its
  kit: a module implementing one behaviour that, given a resource, returns
  the laws its declarations imply (none when it has nothing for it), each
  a name and a test body. Kits are found by that behaviour among the
  modules of the app and its dependencies. A product's own declarations
  ship kits the same way.
- **One entry point.** `use LagrangeTestKit.Laws, domains: [...]` walks
  every resource of the domains, asks every kit for its laws, and
  registers one test per law, keyed
  `law:<kit>:<module>/<law>`. Options per kit (seeds, inputs, callers)
  pass through by kit name.
- **Coverage.** A resource some kit returns laws for, in a domain no laws
  suite walks, is reported by the test form check, with a ceiling per
  app that only goes down.
- **A seventh form.** A file using the laws entry point counts as a
  framework form for `testing/FR-011`.
- **The transitions kit moves** from `test/support` into
  `lagrange_resource`'s `test_kit/`, where `take-test-code-out-of-lib`
  puts a package's test code (`testing/FR-928`), and becomes the first
  registered kit; `use Lagrange.Resource.Test.Transitions` keeps working
  as an alias.

## Non-Goals

- Registering tenant isolation as a law kit. `LagrangeTestKit.TenantIsolation`
  keeps its own entry point; it walks domains already and proves a
  property of the domain, not of one declaration.
- Rewriting the port conformance, surface or examples kits. They keep
  their entry points; registering them as law kits is later work, one kit
  per change.
- Laws a product writes by hand without a declaration. Those stay hand
  tests under the `testing/FR-011` ceiling.
- A property-testing framework. Kits use `stream_data` as they do today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1010` (one laws suite derives every
  registered kit's tests), `testing/FR-1011` (an unwalked declaration is
  reported under a ceiling) and `testing/FR-1012` (a laws suite is a
  framework form, and the transitions kit ships).

## Impact

`lagrange_test_kit` gains one behaviour and one `__using__` entry point.
`lagrange_resource` ships the transitions kit in `test_kit/`, compiled in
test only, which returns a law per action guarded by `RequireState`. The test form check learns one form and
one report. Existing suites are unchanged.

## Consumers

- transitions kit: `packages/lagrange_resource/test/support/lagrange/resource/test/transitions.ex` derives races per guard, but `test/support` is not shipped, so a product cannot reach it.
- RESHER: its document and register extensions ship laws (idempotent repost, reversal, written history, nothing written when refused) for every document and register it declares.

Cost: one behaviour, one entry point, one form and one report in the form check, one kit moved.
Escape hatch: a product keeps calling each kit by its own entry point, as today.
