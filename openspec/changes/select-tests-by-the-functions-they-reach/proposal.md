## Why

`mix prepush` reruns almost the whole suite for small diffs. Its suite
step runs every test whose key moved (`testing/FR-003`), and
`mix gatehouse.affected` selects every test whose closure holds a changed
file (`testing/FR-002`). Both read the closure of `Gatehouse.Tests.Closure`
(`testing/FR-001`), and that closure is too wide.

MEASURED 2026-11-15 on tree `31bce847` (the orchestrator's report):

- The graph has 3986 files and 1612 test files. Closure sizes are p10
  1520, p50 1545, p90 1750 and max 3299 files.
- `text_test.exs` has a closure of 1522 files. The path runs text_test,
  `packages/gatehouse/lib/gatehouse/text.ex:167` (a call to `Gatehouse.SourceRules.listed/3`),
  `source_rules.ex`, `gates.ex`, `steps.ex` and `prompt_names.ex`, which
  holds the glob `packages/*/usage-rules.md`.
- `mix gatehouse.affected --since aaee19ef --explain --dry-run` selected
  1612 of 1612 tests. `packages/gatehouse/usage-rules.md` caused 1448 of
  them. `openspec/changes/archive/2026-12-06-add-a-tenant-scoped-record-reference/rehearsal.txt`
  caused 159, through `ops/lib/loop_rehearsal.ex` and
  `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex`. Only 5 tests
  had a code cause.
- Selections in the dev1 prepush logs are bimodal: about 75 to 310 tests,
  or 1575 to 1612 (`aaee19ef`, `baf90dae`, `c8353ea2`, `ae611db2`,
  `18bd0302`, `014861fb`).

The root cause is that an edge joins two files. Reaching one function of a
module reaches every function of it, everything those reference, and every
file any of them names, transitively. Most of what a test "reaches" it can
never execute.

## What Changes

- **A test reaches functions, not files (`testing/FR-1296`).** The closure
  graph gets one node per function (all arities and clauses together),
  per module body, per module attribute, per file's top-level code and per
  module's docs and types. A remote call reaches the called function; a
  module used as a value, an unknown function or an unknown module reaches
  every public function; a module whose compilation is driven by code (a
  `use`, `@before_compile`, a `Module` call in its body) reaches whole. A
  file named in a string literal is data and stops the walk, unless the
  naming code evaluates or compiles files. The closure (`testing/FR-001`)
  becomes the files of the reached nodes.
- **A key and a selection over the reached nodes (`testing/FR-1297`).** A
  test's key covers the AST hash of each node it reaches, with positions
  stripped, plus the bytes of each non-code file in its closure and of the
  globals. `mix gatehouse.affected` selects a test when its reach holds a
  node the diff added, changed or removed, or a changed non-code file.
  `--explain` names the node (`path: Module.fun`). A comment or a format
  change selects nothing.
- **Soundness is checked, and the old closure is the way back
  (`testing/FR-1298`).** Each rule above that cannot decide fails wide.
  `GATEHOUSE_CLOSURE=module` restores today's file closure. A mutation
  replay injects faults into reached functions and fails when a test that
  fails is not selected. The full run of
  `block-the-next-landing-on-a-red-full-run` stays the safety net
  (`testing/FR-004`).

The design weighs three options, each measured (design.md, "Options"):
function-level reach (chosen), literal file edges that do not propagate
(not enough alone), and per-test runtime evidence (not sound alone).

## Targets

One acceptance target, re-measured by task 5.1 (SCR-006, accepted by
the owner on 2026-11-17, design.md Decision 8):

- the `aaee19ef` to `baf90dae` diff selects under 200 tests. The
  prototype selects 156 (MEASURED 2026-11-16), the node mode 175 after
  SCR-005 (MEASURED 2026-11-17).

The node mode becomes the default (task 5.2) when that target is met
and the replay of task 4.1 reports no failing test that the node
selection misses and the module-level closure selects. The full run on
`main` with the module mode stays the safety net after the switch.

The p50 of a test's own reach, without its app's helper and without the
globals, is recorded with no target: it measures how wide a key is, a
cost, not whether a selection misses a failing test. The prototype
measures 96 (MEASURED 2026-11-16), the node mode 251 after SCR-005
(MEASURED 2026-11-17).

The p50 of the full closure is tracked and has no target. The prototype
reaches 610 files, 380 without the 230 globals. The gap to the own reach
is real reach, not slack: the test helpers of the kernel, the engine and
four other packages reach about 367 files each (the kernel's through
`LagrangeTestKit.start_platform/1`), code that boots before each of
their tests.

## Non-Goals

- Narrowing the globals. Migrations are 224 of the 230 entries and every
  closure holds them; scoping a global is `testing/FR-1097` of
  `key-tests-over-the-lock-rows-they-reach`, which this change does not
  duplicate.
- Narrowing `mix.lock` (`testing/FR-1095`, same change).
- Fixing the under-selection of `CredentialsTest`. That miss is task 2.1
  of `fix-three-load-and-selection-holes-found-on-1109`. It is the opposite
  direction and stays there; task 4.2 here replays its case once it lands.
- Narrowing what a test helper boots. A helper that starts the platform
  puts the platform's code in every closure of its app, and that reach is
  real. Narrowing it (a helper that boots only what an app's tests use)
  is a named follow-up, `narrow-what-a-test-helper-boots`, and not part of
  this change.
- Recording runtime traces. Runtime evidence is weighed in design.md and
  left as a later cross-check.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: modifies `testing/FR-001`, `testing/FR-002` and
  `testing/FR-003`, and adds `testing/FR-1296` to `testing/FR-1298`.

## Impact

- `gatehouse`: `Gatehouse.Tests.Closure` (the graph, the key and
  `affected_in/3`), a new `Gatehouse.Tests.Reach` (the node parser and
  the node graph), `Mix.Tasks.Gatehouse.Affected` (node causes in
  `--explain`), and new `mix gatehouse.reach` (`--compare`, `--stats`) and `mix gatehouse.reach.replay` tasks.
- `docs/agents/gates.md` and `docs/agents/testing-tiers.md`: one line each
  on what a key covers and on `GATEHOUSE_CLOSURE`.
- `docs/agents/measurements.md`: one line for the measurements above.
