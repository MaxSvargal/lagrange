## Why

`mix gatehouse.openspec.approve` refuses a change that has tasks and no
`proposed/contract.yaml` (`verification/FR-1187`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:185`). In lane mode nobody
writes that file: the planner of the loop does, and a lane has no planner.
Every field the refusal asks for is already in the change: the level in
`.openspec.yaml`, the scenario ids in its spec deltas, the test file in the
Verify line of the task that writes each scenario.

## Evidence

- 2026-11-23, Lagrange `land/gates-1123`: approving five drafts the operator
  had approved failed five times with this refusal. The orchestrator wrote
  the five files with a script from those three sources (bf76085e8).

## What Changes

- **Approval derives a missing proposed contract (`verification/FR-1395`).**
  When a change has tasks and no `proposed/contract.yaml`, approve writes
  one: `status: draft`, the level from `.openspec.yaml`, version 1, empty
  `requires` and `resources`, and one scenario per `{#id}` in the change's
  spec deltas, with the test path and app read from the Verify line of the
  task that names the scenario. It prints the file and goes on to approve.
- **Only what it cannot place is refused.** A scenario no task's Verify line
  places is named with its id, and the change is not approved; the derived
  file stays for the author to finish.

## Non-Goals

- No derivation of `requires` or `resources`; an author who needs them
  writes the file.
- No change to a change that already has the file.

## Capabilities

### New Capabilities

- `verification/FR-1395`: approval derives a missing proposed contract.

## Impact

`packages/gatehouse_openspec` (approve) and its tests.
