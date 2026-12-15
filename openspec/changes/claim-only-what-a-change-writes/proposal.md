## Why

On 2026-12-15 about 08:40Z the 178 loop host had 13 `lagrange-loop-*` units active, load 54 of 64 cores and 37G of memory free, while the RESHER watch held about 20 approved changes. Each waited on a lock held for one change, `24-add-purchase-orders`: 10 on the run-wide migration lock, 4 on `path:scr`, 3 on `path:notes`, 1 on `path:contract` and 1 on a glob overlap under `lib/`. None of these locks guards a real conflict:

- `Lagrange.Loop.Locks.of/2` gives every change whose contract adds, modifies or removes a resource the one `migration` lock (`coding-loop/FR-016`, `packages/lagrange_loop/lib/lagrange/loop/locks.ex:22`). Every product change migrates, so at most one product change runs at a time. The landing is already serial (one land queue), and two changes on one resource still meet on its `shape:` lock.
- `claim/2` reads a path a task names relative to its change directory (`scr/`, `notes/legal-sources.md`, `contract`) as a path of the repository root, so every change that writes its own SCR or notes collides with every other one.
- A glob (`lib/resher/purchasing/**`) became the literal lock `path:lib/resher/purchasing/**`, which overlaps nothing it should and is not a path.

The seat's idle record also misread these waits: `Lagrange.Loop.Seat.cause/1` (`packages/lagrange_loop/lib/lagrange/loop/seat.ex:537`) matched the holder path `loop:/home/gate/loops/resher` as `gate_wait`, and a change named `...-checks` or `...-landed` as a gate or land wait. The idle causes the orchestrator reads said "gate" where the cause was a lock.

## Evidence

- 178 loop DB `lagrange_loop_gate`, RESHER watch waiting reasons, 2026-12-15 08:41Z: migration 10, scr 4, notes 3, contract 1, lib glob 1, all "held by loop:/home/gate/loops/resher for change 24-add-purchase-orders".
- 13 active loop units, load 54 of 64 cores, 37G available, same time.

## What Changes

- **Claim the change's own files (`coding-loop/FR-10153`).** A path whose first segment is a part of the change directory (`scr`, `specs`, `proposed`, `notes`, `contract` or an entry of that directory) and no entry of the repository root claims `openspec/changes/<change>/<path>`. A glob claims the directory before its first wildcard.
- **No run-wide migration lock (`coding-loop/FR-10154`).** A contract implies `shape:` locks and `exclusive` only; the serial landing orders migrations. Needs SCR-002 of `start-a-loop-when-a-change-is-approved`, which replaces the migration sentences of `coding-loop/FR-016` and its scenario S7.
- **Count a lock wait as a claim (`coding-loop/FR-10155`).** `Seat.cause/1` reads "waiting on <lock> held by" and "behind exclusive" as `claim`, the seat target, machine limit and share waits as `limit`, and "waiting on <change>" as `dependency`, before any word match.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10153`, `coding-loop/FR-10154`, `coding-loop/FR-10155` (added). FR-10153 narrows the `path:` locks of `coding-loop/FR-402`; FR-10154 replaces the migration lock of `coding-loop/FR-016` through SCR-002.

## Non-Goals

- Union merge for RESHER's `docs/architecture/domains.md` and `docs/roadmap.md` (7 waits): product `.gitattributes`, not platform code.
- `migrates?/2` stays for a later landing rule; nothing calls it.

## Metric

- Approved changes waiting on a migration, change-directory or glob lock: 19 on 2026-12-15. Target 0.
- Idle slots recorded as `gate_wait` while a lock holds them: target 0.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/locks.ex`: `of/2`, `claims/2`, `named/3`, `resolve/4`.
- `packages/lagrange_loop/lib/lagrange/loop/seat.ex`: `cause/1`.
- `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs`, `packages/lagrange_loop/test/lagrange/loop/locks_test.exs` (the S7 test changes with SCR-002), `packages/lagrange_loop/test/lagrange/loop/seat_wait_cause_test.exs`.
