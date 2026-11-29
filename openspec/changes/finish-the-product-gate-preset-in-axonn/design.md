## Context

`ship-a-product-gate-preset` shipped `Gatehouse.Preset :product`,
`Gatehouse.Planner.Diff` and `LagrangeTestKit.Lanes` (tier lanes), and left
the Axonn switch (7.1) open. Two things still keep Axonn on its fork: the
contract and property lanes exist only in `ops/lib/lanes.ex`, and the
duplicated tasks are called by their old names from docs and hooks.

| Evidence | Where |
|---|---|
| fork entry | Axonn `axonn@3c750c545:.gatehouse.exs:4-5` |
| contract lanes | Axonn `axonn@3c750c545:ops/lib/lanes.ex:157-160`, `contract_lanes/1` |
| old task names | Axonn `axonn@3c750c545:CLAUDE.md:74`, `axonn@3c750c545:.claude/hooks/guard-bash.sh:77`, `axonn@3c750c545:.claude/hooks/inject-change-context.sh:63` |
| stale size | `ship-a-product-gate-preset/proposal.md:5` (3,730 lines; real 6,558 plus 5,414 of tests) |

## Goals / Non-Goals

Goal: nothing generic is left in Axonn's `ops/lib` that blocks
`preset: :product`. Non-goals are in the proposal.

## Decisions

### D1 - Contract lanes are a lane source of `LagrangeTestKit.Lanes`

A lane source reads `openspec/changes/*/proposed/contract.yaml` and
`contract.yaml`, groups the grader tests under `contract/**/*_test.exs`
(outside `contract/fixtures/`) by the scenarios' `app:`, and makes one lane
per app with `--exclude pending`. A property lane is the existing tier
mechanism with a tag, so no new code is needed for it beyond a default row.
Enforcement: `packages/lagrange_test_kit/test/lagrange_test_kit/contract_lanes_test.exs`
(`testing/FR-1459/S1` to `S3`).

Rejected: keeping contract lanes in each product, which is the copy that
drifted.

### D2 - Old names are installed aliases, not shipped task modules

`gatehouse_openspec` holds one table of renamed tasks. `mix
gatehouse.install` writes an alias per row into the product root's
`aliases/0` only when no loaded module defines the old task. A shipped
`Mix.Tasks.Openspec.Ash.Sync` module would clash with the product's own
module of the same name while the copy exists. Enforcement:
`packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs`
(`testing/FR-1460/S1` and `S2`).

Rejected: renaming every caller with no alias, which breaks every agent
prompt and hook that still says the old name until all are found.

### D3 - The switch is decided by a side-by-side run

Both gate configurations run on the same five Axonn commits (two green,
three with a known red step). Every step whose verdict differs is recorded
in this change with its cause, and fixed or skipped with a reason before
`.gatehouse.exs` moves. Enforcement: task 3.1's table.

## Reuse record

| Need | Reused | Why not new |
|---|---|---|
| preset steps and planner | `Gatehouse.Preset`, `Gatehouse.Planner.Diff` | shipped |
| tier lanes | `LagrangeTestKit.Lanes` | shipped by the preset's task 3.1 |
| machine-global split | `testing/FR-1198` | planned in `move-the-gate-engines-into-gatehouse` |
| copy detection | `testing/FR-1204` | planned in `flag-a-product-copy-of-the-framework` |
| alias writing | `mix gatehouse.install` | it already writes the gate aliases |
| new code | the contract lane source, the rename table | nothing ships them |

## Risks / Trade-offs

- [The 1,661-line `openspec.ash.verify` does more than the port] -> task 2.2
  compares both on Axonn's open changes before the copy goes.
- [A red step on the preset blocks Axonn's landings] -> `skip:` with a
  reason (D3) and the side-by-side table.

## Migration Plan

1. Ship D1 and D2.
2. Run both gates side by side (D3).
3. Switch Axonn, delete the forks and tasks, and rename callers at leisure.
