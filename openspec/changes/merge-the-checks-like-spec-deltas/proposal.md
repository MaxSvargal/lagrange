## Why

The owner's test design (chat, 2026-12-01) is a ladder, applied to each
check, not a priority between kinds:

1. What can be derived is derived, and nobody writes it.
2. The rest is written as a declaration. A property beats hardcoded values.
3. Where a property does not fit, a table of examples.
4. Where a table does not fit, a compact case over ExUnit that carries the
   platform's setup (tenant, actor, sandbox, fakes, clock) out of the box.
5. Plain ExUnit is the escape hatch: rare, ideally none.

The owner also asked why a requirement is written twice, once as prose in
the spec and once as a test in code, and decided that the check is written
in the declaration language and carried by the change with the spec, and
then chose (2026-12-01) that checks live in code and merge like spec
deltas, not under `openspec/specs/`.

Today the kit has every rung but nothing makes a lane climb it, and the
spec holds only prose:

- `Lagrange.Examples` (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples.ex:70`,
  tables at `:80`, properties at `:152`) is specified by `verification/FR-001`,
  `verification/FR-002` and `verification/FR-015`, yet outside fixtures and
  meta tests no Lagrange package has a companion, and RESHER has none in
  602 test files. The 1201 kit work went to derived suites only.
- A change's contract tests are copied into live test files on archive
  (`testing/FR-080`, `openspec/promoted.tsv`). A copy is not a merge: each
  change adds its own file, and the next change that alters the same
  scenario finds the live test only through the ledger.
- A scenario is linked to a live test by its key (`testing/FR-016`), and a
  skeleton is a failing ExUnit test (`testing/FR-018`), so the person's
  numbers are retyped by the coder.

## What Changes

- **Checks live in code, changes carry their delta.** A check's home is
  `test/checks/<capability>/<requirement>_check.exs` in the package that
  owns the capability (RESHER: under `test/checks/`), one module per
  requirement, one test per scenario keyed by its id. A change carries the
  whole module of each requirement it adds or changes in
  `checks/<capability>/`, and lists the ones it removes. While the change
  is open its checks run from the change folder, as contract tests do now.
  Archive merges them the way spec deltas merge: added writes the file,
  modified replaces it, removed deletes it. A home file that changed after
  the change was cut stops the archive, as a spec delta conflict does.
  The home path follows from the requirement id, so no promotion ledger is
  needed for new changes.
- **One DSL for rungs 2 to 4.** `Lagrange.Checks`, built on
  `Lagrange.Examples` and its properties: `property` (sequences drawn from
  the actions the contract names, laws that must always hold, refused steps
  leave state unchanged), `example`, `examples` (a table over shared
  fields), and `case` (a compact ExUnit test with the platform setup).
  Plain ExUnit needs `escape: "reason"` and is counted.
- **Validate compiles the checks.** `openspec validate --strict` compiles a
  change's checks against its contract (`contract.yaml` names the
  resources and actions a check may name), and fails a scenario that has
  neither a check nor a derived suite that lists its id.
- **Derived first.** A derived suite lists the scenario ids it covers, so
  tenant isolation, the access matrix, constraint refusals and read after
  write are never written by hand.
- **Authoring.** The `lagrange-test-kit` skill and the proposal skill write
  the check with the scenario and pick the lowest rung that fits; the
  scenario skeleton renders a check stub, not an ExUnit module.
- **Metric.** The weekly report shows scenarios per rung (derived, property,
  table, case, escape) per repository; escapes ratchet down.

## Consumers

- Lagrange: `packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_skeleton.ex`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/archived_scenarios.ex`,
  `packages/lagrange_resource/test_kit/lagrange/test_kit/examples.ex`,
  `packages/lagrange_test_kit/lib/lagrange_test_kit.ex`,
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-test-kit/SKILL.md`.
- RESHER: change 243 pilots it on `warehouses-and-bins`.

Cost: one compile of the checks in `validate`; a merge step in archive.
Escape hatch: `escape:` on a plain ExUnit check, counted in the report.

## Impact

The person writes each requirement once: prose for people, the check for
the machine, both approved together in one change, and later changes edit
a check the same way they edit its requirement. Tests stay in code with
standard paths, coverage and mutation. Promotion (`testing/FR-080`) stays
for archived changes that already have rows. This changes the change
layout and the archive, so the person approves it.
