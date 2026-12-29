## Why

The archive of a change moves its deferred tasks to their targets and leaves behind the person files those tasks name. The marker then names no file, or names the target's own file of the same number, so the person is shown the wrong action. `packages/gatehouse_openspec/lib/gatehouse/open_spec/later.ex:43` moves the lines only (see `## Evidence`).

## What Changes

- The archive copies each person file a moved task names into the target change under the next free number, and the moved task names the copy (`verification/FR-10633`).

## Capabilities

### Modified Capabilities

- `verification`: a moved task keeps its person file.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Later`.

## Consumers

- RESHER, Axonn and Reelsberry archive with the same command and gain the copy with the pin.
  Cost: none.
  Escape hatch: a task whose marker names no person file moves as before.

## Evidence

- Commit `4ace0cb2c1` (2026-12-29) moved three person files by hand after 361 changes were archived: their moved tasks named `person/001-...` files that only the archived changes held.
