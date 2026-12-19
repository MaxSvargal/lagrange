## Context

A posted document is a row with lines, and its post writes rows of another
domain (a ledger). The laws of `testing/FR-1265` and `verification/FR-1244`
were written for a row that carries its own state: they draw a row without
children, compare the rows of the declaring domain and evaluate a measure on
the in-memory struct. On a document they pass for any engine (Resher SCR-048
of change 18, SCR-056 of change 17, task 4.7 of change 19).

## Evidence

- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generator.ex:100`
  (base): `row/2` draws the public writable attributes only.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/relation_laws.ex:91`
  (base): `TenantRows.resources([setting.resource, Info.domain(setting.resource)])`.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/action_laws.ex:117`
  (base): `Ash.Expr.eval(expression, record: row, resource: resource)`, no load.
- Resher `openspec/changes/19-build-settlements-engine/tasks.md` task 4.7,
  decision of lane 19-lane-1: both sides of the measure come out
  `{:unmeasured, _}` and compare equal.

## Goals / Non-Goals

Goal: each of the four laws fails on a probe document whose engine posts
nothing, and catches a doubled post, a leaky unpost, a one-sided transfer
and an order-dependent post in another domain. Non-goals are in the
proposal.

## Decisions

- **D1. Lines are the `has_many` children that cannot exist without the
  row.** `Generator.lines/1` takes a `has_many` whose destination attribute
  does not admit nil (not manual, not to itself); `Generator.document/2`
  draws one to three of each, without the keys `Given.document/3` fills
  (the back key, the tenant key and required parents). A ledger row keyed
  to its recorder by a nullable column is not a line. Reuse: `Given.seed/4`
  seeds each line, so a product's configured generator and its required
  parents apply as for any row.
- **D2. `on:` on the four laws names the domains or resources the action
  writes.** The compared set is the resource's domain, the resources its
  relationships reach (the default when nothing is declared) and `on:`.
  `TenantRows.compared/2` builds it; `TenantRows.moved?/3` and `moved!/3`
  hold the rule that a declared `on:` must see a row added, changed or
  removed in some draw. Rejected: a runtime trace through Ash telemetry:
  event names are per domain, and `Ash.Seed` writes emit none.
- **D3. `idempotent` compares the compared rows after one and two runs** as
  well as the row; `inverse` keeps its measure as the oracle and loads the
  calculations and aggregates the expression names (`Ash.Filter.list_refs/1`,
  `Ash.load!/3`) before `Ash.Expr.eval/2`. Rejected: an ad hoc
  `Ash.Query.calculate/4` of the expression, which needs a declared type.
- **D4. No new entity.** The SCR's `sample` hook is not added: the
  configured generator of a resource already is the product's sample
  (`Given.seed/4`).
- **D5. Each `conserves` draw runs inside `TenantRows.trial/3`**, as each
  `commutes` order already does: its rows are rolled back or put back, so
  the tenant does not grow from draw to draw. Measured on the fixture: 312 s
  for 100 draws while documents and movements piled up, 18 s with the trial.

## Risks / Trade-offs

- [A product law that held because no line was drawn turns red] -> the red
  is a real finding; the hand-back of the pin raise names it.
- [More reads per draw: the compared resources before and after each
  action] -> bounded by one fresh tenant and the law's draw count.

## Forward review

### Related changes

- `verification/FR-1244` and `testing/FR-1265`: extended, not replaced.

### Options

Two-way door: test-kit code and an optional DSL option with a default.

### Load and time budget

Two or three reads of the compared resources per draw, in one tenant.

### Complexity

Four small functions in the test kit, one option on four entities.

### Resource bounds

One to three lines per relationship; the draw count of `Properties.runs/0`.

### Recursion and re-entry

A line of a line is not drawn; a relationship to the resource itself is skipped.

### Failure and degraded mode

A declared `on:` that nothing moves fails loudly; no declaration keeps today's behaviour plus the reached resources.

### Security and tenancy

Reads stay in the law's fresh tenant, as the product's member scope.

### Public interface

The option `on:` on `idempotent`, `inverse`, `commutes` and `conserves`.

### Observability

A failure prints the drawn document with its lines and the rows the two runs leave.

### Second and third step

Resher declares the laws on `ResherTest.StockProbe`, `ResherTest.LedgersProbe.Operation` and `ResherTest.SettlementsProbe` with `on:` naming its ledger domains.
