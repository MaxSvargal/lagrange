## Why

A loop slot's build kept `_build/test/lib/gen_smtp` and `_build/test/lib/ranch` after
`mix.lock` stopped naming either. Their `src` links pointed into `deps/`, which no
longer held them, so `Gatehouse.OpenSpec.Warm.check/1` reported both as dangling
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:35`) and every gate in
that slot ended `not_ready`. `mix gatehouse.worktree.warm` could not mend it: the
locks differed, so it prepared cold, and `deps.get` plus `compile` leave a library
that the lock dropped in place. The check then still found the two links and refused
with "still lacks a dependency artifact"
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:238`).

MEASURED 2026-12-04 on 217, slot 3 of `lagrange-791e6889`: two changes,
speed-up-the-dev-loop and read-a-products-openspec-dialect, parked `not_ready` on
this cause, and three runs of the first held the change on the same ask. Deleting the
two directories by hand made `warm` report the slot warm, and both changes ran again.
The fix belongs where the build is read: a library the lock does not name is not a
dependency artifact the worktree lacks.

## What Changes

- **`testing/FR-1751`: a build library the lock no longer names is dropped, not
  reported.** `mix gatehouse.worktree.warm` removes each `_build/<env>/lib/<name>`
  whose name is neither a package in the worktree's `mix.lock` nor an application
  of the project or its path dependencies, before it checks the build. The check
  itself skips such a library, so a gate run's readiness check stops refusing a slot
  over a library no compile will ask for.
- The removal prints one line per library it removes, naming it and the lock.

## Out of scope

- Fetching what the lock names: `admit-trains-and-lane-worktrees-by-their-lock`
  (`coding-loop/FR-832`) owns that.
- Pruning `deps/`: a library in `deps/` that the lock dropped is harmless to the
  check.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex` and its test.
- Operator: a slot whose lock dropped a dependency warms itself, so no loop run parks
  `not_ready` on it.
