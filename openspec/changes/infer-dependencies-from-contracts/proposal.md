## Why

The watch starts a change once its `depends_on` is archived
(`start-a-loop-when-a-change-is-approved`), so a missing dependency
starts a change before the code it builds on exists. On 2026-11-05
RESHER's metadata missed dependencies its own roadmap named for 11
changes; nothing found them but a one-off script. RESHER's roadmap also
keeps parallelism rules in prose: one writer of a register at a time,
one change to an area of the schema at a time.

Both are already written down. Each contract lists the resources a change
adds or modifies (`resources:` with `module:` and `operation:`), and
every other change names the modules it uses in its artifacts. What no
contract records is which existing resources a change only writes.

## What Changes

- **A finding for a dependency the artifacts imply.** When an open change
  names a module the tree does not define, and another open change's
  contract adds it, that change must be reachable through `depends_on`.
  `--fix` adds it, unless that would close a cycle.
- **Locks derived from the contract.** A resource the contract modifies
  or removes takes a shape lock; a module under a new top-level `writes:`
  key takes a write lock. `mix gatehouse.openspec.locks` prints them, and
  the watch holds them (`coding-loop/FR-016`).
- **Owners of a resource approve changes to its shape.**
  `openspec: [owners:]` maps module prefixes to people.

## Non-Goals

- Reading code to infer order or locks: an open change has no code yet.
- Removing a dependency the artifacts do not imply: a person may order
  work for reasons the artifacts do not show.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1022`, `verification/FR-1025` and
  `verification/FR-1019`.

## Impact

- `packages/gatehouse_openspec`: the finding in `mix gatehouse.openspec.status`
  and `OpenSpec.checks/0`; `SpecRefs` exposes reading refs from any text;
  `mix gatehouse.openspec.locks`; `owners:` in the `openspec:` defaults and
  the owner check in `approve`; the contract grader and the `lagrange`
  schema's contract template accept `writes:`.

## Consumers

- RESHER: its 82 contracts list their resources; the first run reports
  what the 2026-11-05 reconciliation missed, if anything, and warns for
  each `critical` contract until it gains `writes:`. Cost: one pass over
  the critical contracts. Escape hatch: `writes: []`.
- axonn, Reelsberry. Cost: none until a contract lists resources.
