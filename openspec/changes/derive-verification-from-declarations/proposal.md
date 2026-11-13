## Why

A product on Lagrange writes most of its tests by hand, and most of what it
writes restates a declaration. RESHER at `67ba0cbf` (orchestrator's
classifier, about 25% accurate) has 80,897 test lines; about 25,400 are
boilerplate outside test blocks, and of the 55,500 lines of test bodies
about 10,500 restate what a declaration already says and about 12,000 more
would with a declaration that does not exist yet (permission catalogue,
screen controls, constraints, laws). The boilerplate is threading:
`tenant:` 1,897 times in 127 files, `actor:` 950, `authorize?: false` 435,
622 tenant creations with 38 local copies of the helper.

The platform derives tests already: examples, base examples, access and
transition refusals, outcome and sequence properties, isolation sweeps,
transitions races, port, renderer and router suites. These are a pile, not
a system:

- a product must know each kit by name, and nothing finds a declaration
  fact no kit covers;
- no derived checker is itself proven: on 2026-11-06 RESHER's kit rewrites
  caught 0 of 10 injected faults (`make-the-test-kits-catch-a-products-faults`);
- the cost of running them is per file, not per declaration.

Around the tests the same gap shows. An action has `ensures` but no
precondition, and every contract only records in production
(`verification/FR-005`). 9 of the 92 entities and sections of the Spark
DSLs under `packages/` carry `examples:`. A product's Ash domains have no
compile-time boundary. The loop's locks are only `shape:`, `migration` and
`exclusive`, so two lanes on one requirement or one file start together.

ADR 0014 decides the frame. This change turns it into requirements and
stages, the first of which is small and lands alone.

## What Changes

- **One kit anatomy** (`testing/FR-1267`). A behaviour
  `LagrangeTestKit.Kit` in `lagrange_test_kit`; every package that defines
  a Spark DSL extension implements it in its `test_kit/` with verifiers,
  generators, laws, an inventory, `custom` escapes and a ceiling. Kits are
  found by the behaviour, never named by a product.
- **An inventory of coverage** (`testing/FR-1268`). `mix
  lagrange_test_kit.inventory` lists each declaration fact of a project,
  the checker that covers it, the requirement that checker grades and its
  mutant, and reports a fact with neither a checker nor a `custom` reason.
  Report-only in stage 1.
- **One scope per test, one world per tier** (`testing/FR-1269`,
  `testing/FR-1270`). The case builds a `Lagrange.Scope` from the test's
  tags; the tier's template database holds the product module's tenants
  and actor kinds, built once.
- **Selection and ratchet by declaration** (`testing/FR-1271`,
  `testing/FR-1272`). A diff reruns the derived tests of the declarations
  it touched; hand-written test lines and `custom` escapes per declaration
  only fall.
- **Proof** (`verification/FR-1240`, `verification/FR-1241`). Each checker
  names a declaration mutant its own suite must kill; the kits' sources sit
  under the mutation survivor row.
- **New derivations** (`verification/FR-1242` to `verification/FR-1245`).
  Pairwise covering arrays for the matrix's real calls in precommit;
  identity collisions and type round-trips; declared laws of order
  independence, conservation and compensation; golden files for printed
  forms.
- **A row that draws** (`verification/FR-1246`). An examples row field may
  be `draw(generator)`; the row runs as a property and prints a shrunk
  failure as a literal row.
- **Contracts on actions** (`verification/FR-1247`, `verification/FR-1248`,
  MODIFIED `verification/FR-005`). `requires` joins `ensures` in the
  `verification` section; dev and test always assert; production records by
  default and refuses when the product chooses; the derived property filters
  by `requires` and holds `ensures` and invariants.
- **Examples in code** (`verification/FR-1249` to `verification/FR-1251`).
  Every public DSL entity and section carries `examples:`; a generated
  part of each `usage-rules.md` comes from the DSL docs; doctests for pure
  functions only, and every one runs.
- **Fitness functions** (`verification/FR-1252` to `verification/FR-1254`).
  A product's Ash domains are boundaries; a rule line names its check; a
  generated entity passes every gate and the inventory untouched.
- **Lanes never overlap** (`coding-loop/FR-402`, `coding-loop/FR-403`). A
  lane's claim is derived from its change (task paths, requirement deltas,
  shape locks), and every start path refuses an overlapping one.

## Non-Goals

- Restating the sibling draft `derive-a-products-tests-from-its-declarations`
  (lane `testkit-ext`). Its resource kit, product module, access matrix,
  `derived.lock`, constraint refusals, screen actions, reachability,
  `:gate` profile, refusal helpers, `assert_laws/2`, idempotent and inverse
  laws and per-resource `hand_lines.ceiling` are its own. This change gives
  them a place in one anatomy and builds on them.
- A second invariant language. A resource `invariant` is the one
  `declare-invariants-once` declares.
- A screen DSL. `remove-the-record-screen` removes `LagrangeWeb.Screen`;
  screen conformance reads the router, the renderers and a screen's
  control-to-action map.
- Deriving a business rule's expected value, whether a declaration is
  right, cross-resource rules nobody declared, concurrency beyond guarded
  transitions, external providers' semantics, experience, migrations,
  performance, or security outside declared policies (ADR 0014 section 11).
- Generated test files in a product's tree.
- Fixed time targets. Each stage records `MEASURED` numbers by the method
  in design.md; the numbers are the implementation's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: kit anatomy, inventory, case scope, tier world, selection and
  hand-line ceiling per declaration.
- `verification`: proof of derived checkers, new derivations, drawing
  rows, action contracts and their production mode, examples in code,
  fitness functions.
- `coding-loop`: derived lane claims and one claim check at every start.

## Impact

- `packages/lagrange_test_kit`: `LagrangeTestKit.Kit`, the inventory task,
  the case scope, the tier world, selection and the hand-line ceiling.
- `packages/lagrange_resource`: its kit module; `requires` in
  `Lagrange.Resource.Verification`; identity and round-trip derivations;
  the production mode in `Lagrange.Verification.Runtime`.
- `packages/lagrange_engine`: its kit module over `Lagrange.Examples`;
  `draw/1` rows; flow compensation laws.
- `packages/lagrange_kernel`, `packages/lagrange_admin_kit`: kit modules
  and `examples:` on every public entity.
- `packages/gatehouse`: the examples, doctest and rule-check steps; the
  mutation row over kit sources.
- `packages/lagrange_gen`: the generated entity shape and domain
  boundaries.
- `packages/lagrange_loop`: path and requirement locks in
  `Lagrange.Loop.Locks`, the shared claim check.
- No product resource changes in this change.

## Consumers

- RESHER (`packages/*` through its `mix.exs` pin): derived checks replace
  about 10,500 lines today and 12,000 more as its declarations land; the
  scope and world take most of 25,400 boilerplate lines; its gate-tool
  tests (about 11,300 lines) leave once it runs the platform's gates.
  Cost: one product module, one `use` per domain, the catalogue file, the
  domain boundary opt-outs listed once.
  Escape hatch: a `custom` reason per fact; kits run report-only until a
  product turns the inventory on; contracts keep `:record` in production.
- Reelsberry, Axonn: the same kits through their pin; Axonn's router and
  journey suites move under the web kit's inventory rows.
  Cost: as for RESHER, smaller.
  Escape hatch: as for RESHER.

## Open Questions

- The permission catalogue: a pinned file (the sibling's `access.matrix`)
  or a Spark section. Recommendation: the file, as the sibling has it; a
  section would let the policy author edit the oracle in the same diff.
- The hand-line key: the sibling's per-resource row, or the inventory's
  declaration key. Recommendation: the sibling ships per resource; stage 7
  widens the key, keeping its rows.
- `verification/FR-027` says no gate reads the mutation report;
  `gate-on-a-mutation-survivor-ceiling` (approved on the land branch, not
  in this base) already makes the ceiling the exception.
  Recommendation: `verification/FR-1241` uses that ceiling step and adds
  no second reader.
- The production mode's grain: per product, or per contract.
  Recommendation: per product with a per-contract override, so a money
  check can refuse while a reporting check records.
- Claim grain for a contract app named without task paths: the app's tree
  or no path claim. Recommendation: the app's tree; a coarse wait is
  cheaper than a trial-merge conflict.

## Evidence

- RESHER `67ba0cbf`, 2026-11-14, orchestrator's classifier: the counts in
  ADR 0014 Grounding.
- `make-the-test-kits-catch-a-products-faults`: 0 of 10 faults caught on
  2026-11-06.
- `packages/**/lib`: 50 `%Spark.Dsl.Entity{}` and 42 `%Spark.Dsl.Section{}`
  definitions, 9 `examples:` lists (grep on `0d7a4bad5`).
- `Lagrange.Loop.Locks.of/2`: only `shape:`, `migration`, `exclusive`.
