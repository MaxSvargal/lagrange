## Why

The watch starts a change once its `depends_on` is archived
(`start-a-loop-when-a-change-is-approved`), so a missing dependency
starts a change before the code it builds on exists. On 2026-11-05
RESHER's metadata missed dependencies its own roadmap named for 11
changes; nothing found them but a one-off script. RESHER's roadmap also
keeps parallelism rules in prose: one change to an area of the schema
at a time.

Both are already written down. Each contract lists the resources a change
adds or modifies (`resources:` with `module:` and `operation:`), and
every other change names the modules it uses in its artifacts.

## What Changes

- **A finding for a dependency the artifacts imply.** When an open change
  names a module the tree does not define, and another open change's
  contract adds it, that change must be reachable through `depends_on`.
  `--fix` adds it, unless that would close a cycle.
- **Shape locks derived from the contract.** A resource the contract
  modifies or removes takes a shape lock. `mix gatehouse.openspec.locks`
  prints them, and the watch holds them (`coding-loop/FR-016`).
- **Write locks from `writes:`.** A change that reposts a register
  without reshaping it lists the resource under `writes:`; it takes a
  shared write lock that conflicts with another change's shape lock.
  RESHER keeps four changes exclusive by hand for want of it (158
  `design.md:51`).

## Non-Goals

- Reading code to infer order or locks: an open change has no code yet.
- Removing a dependency the artifacts do not imply: a person may order
  work for reasons the artifacts do not show.
- Resource owners. The owner's simplification review (2026-11-05)
  deferred them (design, Deferred).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1022`, `verification/FR-1025`
  and `verification/FR-1032`.

## Impact

- `packages/gatehouse_openspec`: the finding in `mix gatehouse.openspec.status`
  and `OpenSpec.checks/0`; `SpecRefs` exposes reading refs from any text;
  `mix gatehouse.openspec.locks`.

## Consumers

- RESHER: its 82 contracts list their resources; the first run reports
  what the 2026-11-05 reconciliation missed, if anything. Cost: none.
  Escape hatch: `--fix`, or a `depends_on` a person writes.
- axonn, Reelsberry. Cost: none until a contract lists resources.
