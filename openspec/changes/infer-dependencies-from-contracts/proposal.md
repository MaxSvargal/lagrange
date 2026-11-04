## Why

The watch starts a change once its `depends_on` is archived
(`start-a-loop-when-a-change-is-approved`), so a missing dependency
starts a change before the code it builds on exists. On 2026-11-05
RESHER's metadata missed dependencies its own roadmap named for 11
changes; nothing found them but a one-off script. Yet the facts are
written down: each contract lists the resources a change adds
(`resources:` with `module:` and `operation: added`), and every other
change names the modules it uses in its design, tasks, specs and
contract.

## What Changes

- **A finding for a dependency the artifacts imply.** When an open
  change names a module the tree does not define, and another open
  change's contract adds it, that change must be reachable through
  `depends_on`. The status check reports both changes and the module.
- **`--fix` adds it.** `mix gatehouse.openspec.status --fix` adds the
  adding change to `depends_on` and changes nothing else.

## Non-Goals

- Reading code to infer order: an open change has no code yet.
- Removing a dependency the artifacts do not imply: a person may order
  work for reasons the artifacts do not show.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1015`.

## Impact

- `packages/gatehouse_openspec`: the finding in the status check, over
  the module names `SpecRefs` already reads and the contracts' resources.

## Consumers

- RESHER: its 82 contracts list their resources; the first run reports
  what the 2026-11-05 reconciliation missed, if anything. Cost: none.
- axonn, Reelsberry. Cost: none until a contract lists resources.
