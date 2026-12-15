# SCR-002: `coding-loop/FR-016` serializes every change that migrates on one run-wide lock, and starts new work before a returned landing

Status: accepted

Recommended: accept the proposed text: no run-wide migration lock (`coding-loop/FR-10154`), returned changes first (`coding-loop/FR-10157`); behaviour YES.

Covers: openspec/changes/start-a-loop-when-a-change-is-approved/specs/coding-loop/spec.md#coding-loop/FR-016

## Trigger

Signature: cost
Criterion: `coding-loop/FR-016`, scenario S7
Iterations affected: 0 (found by lane lgloopcap-1215 reading the 178 loop DB on 2026-12-15)
Cost to date on this criterion: about 10 RESHER changes held at once on 2026-12-15, with free cores and memory

## Current text

> The watch SHALL hold, for each live loop, the locks its change implies (`verification/FR-1025`): an exclusive lock on each resource whose shape the change changes, and the repository's one migration lock when its contract lists any resource as `added`, `modified` or `removed`. A landing whose diff touches a path under `loop: [migration_paths:]` (default `priv/repo/migrations` and `priv/resource_snapshots`) SHALL take the migration lock before its rebase (`coding-loop/FR-032`), waiting while another live loop holds it.

> Among startable changes it SHALL start them in the order of `coding-loop/FR-492`: priority as that requirement reads it, lowest first and unset last, then the number of changes waiting on each, most first, then change id.

> S7: **THEN** it starts C, and `status` lists D as waiting on the migration lock held by C's loop

## Why the loop cannot satisfy it

Every product change adds or changes a resource, so the one migration lock lets one product change run at a time. On 2026-12-15 about 08:41Z the RESHER watch on 178 held 10 approved changes "waiting on the migration lock held by loop:/home/gate/loops/resher for change 24-add-purchase-orders" while the host ran 13 loop units at load 54 of 64 cores with 37G free. The landing side was never built (`migrates?/2` has no caller) and the land queue already lands one branch at a time, so the lock adds waits and no order. Two changes on one resource still meet on its `shape:` lock.

The start order also puts a change whose landing the train returned among new work. `retry-a-converge-on-a-transient-host-fault` was returned on 2026-12-14 14:27Z and not resumed while more than 100 new loops started.

## Fault layer

Spec

The lock was written before the serial land queue existed; the order before returned landings were resumed by the watch.

## Proposed replacement

> In the first paragraph, replace "an exclusive lock on each resource whose shape the change changes, and the repository's one migration lock when its contract lists any resource as `added`, `modified` or `removed`. A landing whose diff touches a path under `loop: [migration_paths:]` (default `priv/repo/migrations` and `priv/resource_snapshots`) SHALL take the migration lock before its rebase (`coding-loop/FR-032`), waiting while another live loop holds it." with "an exclusive lock on each resource whose shape the change changes, and no run-wide migration lock (`coding-loop/FR-10154`): the serial landing orders migrations."

> Replace "Among startable changes it SHALL start them in the order of `coding-loop/FR-492`:" with "Among startable changes it SHALL start first those whose landing was returned (`coding-loop/FR-10157`), and within each group in the order of `coding-loop/FR-492`:".

> S7: replace the THEN with "**THEN** it starts both C and D, and no waiting reason names a migration lock". The scenario moves to `coding-loop/FR-10154/S1`.

## Behavior change?

**YES**

Changes that add or change different resources run side by side, and a returned landing's change takes the next free slot before new work.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (S7 stays listed; its test moves to the FR-10154/S1 tag in the same file)
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (no change: built by `claim-only-what-a-change-writes` and `land-a-returned-run-before-new-work`)
- [ ] tests for `coding-loop/FR-016/S7` (`packages/lagrange_loop/test/lagrange/loop/locks_test.exs`, now also tagged `coding-loop/FR-10154/S1`)

## Alternatives considered

Keep the lock at landing only. Rejected: the land queue is already serial. Lock by migration path at claim time. Rejected: a change cannot know its migration's file name before it generates it, and Ash names snapshots per resource, which the `shape:` lock covers.

## Decision

By: person
Date: 2026-12-15
Rationale: as recommended
