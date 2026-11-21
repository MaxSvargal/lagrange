## Why

Axonn's author fixes a gate in Lagrange and then ports the fix by hand into
Axonn's fork, which has drifted by up to 1,078 lines per file. This change
is a follow-up to `ship-a-product-gate-preset` (in progress, tasks 4.1, 6.1
and 7.1 open) and `keep-one-copy-of-the-tooling` (approved, 0 of 10). It
edits neither; it names what they leave out and corrects one figure.

Read on 2026-11-21 at Axonn main 3c750c545:

- `ship-a-product-gate-preset`'s proposal sizes Axonn's `ops/` at 3,730
  lines. `ops/lib` is 35 files and 6,558 lines; `ops/test` is 62 files and
  5,414 lines.
- `axonn@3c750c545:.gatehouse.exs:4-5` names `gates: Ops.Gates` and `planner:
  Ops.DiffScope`; `ops/lib/gates.ex` is 688 lines and hand-writes every
  step. Same-path near-copies of Lagrange `ops/lib` differ by 1,078 lines
  (`gates.ex`), 705 (`gates/runs.ex`), 700 (`lanes.ex`) and 317
  (`gates/source_rules/core.ex`). `ops/baselines/effects_check.tsv` and
  `hand_made_test_lines.tsv` are byte-identical to Lagrange's.
- `axonn@3c750c545:ops/lib/lanes.ex:157-160` builds the contract, tier, live and property
  lanes. `contract_lanes/1` runs every
  `openspec/changes/*/contract/**/*_test.exs` outside `contract/fixtures/`
  under the app the change's scenarios name. No shipped lane table does
  this; `LagrangeTestKit.Lanes` (from the preset's task 3.1) builds tier
  lanes only, and `move-the-gate-engines-into-gatehouse` (draft) moves the
  machine-global split (`testing/FR-1198`).
- About 4,322 lines of `apps/*/dev/mix_tasks` duplicate tasks the pin ships
  under new names (`openspec.ash.sync` 689 lines against
  `gatehouse.openspec.ash_sync`, `openspec.ash.verify` 1,661,
  `openspec.archive.ready` 477, `openspec.evidence` 368, `openspec.hygiene`
  268, `docs.reads` 310). Axonn's callers use the old names:
  `axonn@3c750c545:CLAUDE.md:74`, `axonn@3c750c545:.claude/hooks/guard-bash.sh:77`,
  `axonn@3c750c545:.claude/hooks/inject-change-context.sh:63`.

## What Changes

- **Contract grader lanes ship in the kit** (`testing/FR-1459`).
  `LagrangeTestKit.Lanes` gains the contract lanes Axonn builds by hand: a
  lane per app named by a change's `contract.yaml` scenarios, over its
  grader tests, fixtures excluded, and a property lane by tag. The product
  declares app names and env only.
- **The old task names keep working** (`testing/FR-1460`). `mix
  gatehouse.install` writes a Mix alias in the product root for each
  renamed task the product has no module for (`openspec.ash.sync` to
  `gatehouse.openspec.ash_sync`, and the rest of one table in
  `gatehouse_openspec`), so docs and hooks keep working while a product
  deletes its copy. A product module still holding a name is listed and
  left alone.
- **Axonn switches after a side-by-side run.** Both gates run on the same
  commits, every verdict difference is recorded and resolved, and then
  Axonn takes `preset: :product` as `ship-a-product-gate-preset` task 7.1
  says, deletes the forks, the duplicated tasks and the two baselines.

## Non-Goals

- Editing `ship-a-product-gate-preset` or `keep-one-copy-of-the-tooling`:
  their tasks stay theirs; this change's tasks run after or beside them.
- Moving the scheduler, guard, layers or memory split:
  `move-the-gate-engines-into-gatehouse`.
- The copy check itself: `flag-a-product-copy-of-the-framework`
  (`testing/FR-1204`) catches a product module named like a shipped one.
- Framework defaults for the source-rule rows:
  `default-the-framework-rows-of-a-product-gate`.
- Reelsberry's switch, which `ship-a-product-gate-preset` does not plan;
  task 4.1 here covers its hand-listed steps.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1459` and `testing/FR-1460` beside
  `testing/FR-1132` to `testing/FR-1137`.

## Impact

- `lagrange_test_kit`: `LagrangeTestKit.Lanes` contract and property lanes.
- `gatehouse_openspec`: the rename table; `gatehouse`: `mix gatehouse.install`
  writes the aliases.
- Axonn: `ops/lib`, `ops/test`, `ops/baselines`, `apps/*/dev/mix_tasks`,
  `.gatehouse.exs`, `CLAUDE.md` and `.claude/hooks`.

## Consumers

- Axonn, through `axonn@3c750c545:ops/lib/lanes.ex:157-160` and `axonn@3c750c545:.gatehouse.exs:4-5`.
  Cost: one side-by-side run of both gates and the deletion.
  Escape hatch: `skip:` with a reason per preset step, as
  `testing/FR-1132` allows.
- Reelsberry, through its `.gatehouse.exs` step list.
  Cost: the preset in place of the list.
  Escape hatch: the same.

## Assumptions

- Axonn's `ops/lib/lanes.ex` property lanes are tag-selected, as its
  `named_lanes("properties", _)` reads; task 1.1 confirms it.
