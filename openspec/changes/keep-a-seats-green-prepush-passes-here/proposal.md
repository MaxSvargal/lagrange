## Why

A prepush routed to a seat records its pass and verdict on this checkout
(`testing/FR-1446`, `testing/FR-1487`), but the per-file test passes stay
in the seat's own pass store (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:647`). The next prepush of a child commit on this
checkout finds no pass for any test file and runs every suite again, even
when the child changes no file any test reads.

## Evidence

- 2026-12-01, Axonn: the prepush of 1aabd050a ran on the 217 lane gate
  and went green ("recorded this pass on 1aabd050a"). The next push,
  b4471a5a5, added only `openspec/changes/**` files. Its prepush ran on
  the Mac and selected 1612 + 342 of 1954 test files, about an hour and a
  half of suites. The same push from a checkout that ran its own green
  prepush selected 5 + 4 files (push of b51dfff50).
- `rerun-an-overload-red-only-where-load-can-change-it` design: "a remote
  seat has its own pass store, which does not hold the first run's passes".

## What Changes

- A green `prepush` a seat ran on the tree this checkout holds records the
  key of every test file of that tree in this checkout's pass store, in
  the attached run (`Remote.run/2`, `Remote.start/4`) and in a detached
  run's `settle/3`. A key is the hash of the file's closure, and a green
  prepush leaves the seat with a pass for each, so the record is the
  seat's verdict, not a guess.
- A red run, a run on another tree, a `precommit` or a `step:NAME` run
  records no test pass.

## Capabilities

### New Capabilities

### Modified Capabilities
- `testing`: adds `testing/FR-1642`.

## Impact

`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex` and one test file.
