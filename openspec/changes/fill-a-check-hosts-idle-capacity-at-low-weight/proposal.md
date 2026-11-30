## Why

The owner, 2026-11-27 (translated): "We moved server 178 to more powerful hardware, it has 64 cores now. Rebalance the
settings for it and plan how we can load it fully and constantly." Gate runs reach the check host in waves: idle hours
at night, then 0 to 8 seats held at once. Admission (`admit-a-gate-run-by-cpu-pressure-and-free-memory`) fills the
host while gates wait; nothing uses it between waves: the only work the check host starts on its own is the nightly
whole proof of `lagrange-green-full.timer`
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-green-full.timer.j2`), and the lane gate
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:905`) runs only what a client sends. Work that would make the next gates cheaper or safer waits for a
person or a timer: warm seat builds after `main` moves, whole-suite proofs with their selection recall, and repeat runs
that find flaky tests before a train meets them.

## Evidence

- On 178 the gates come in waves, idle hours at night and 0 to 8 seats held (the orchestrator's account of
  2026-11-27, from the seat logs).
- What exists, matched first:
  - Approved, not built (0 of 2 tasks): `deployment/FR-1523` keeps a warm build of each repository's `main` on the check
    host and seeds stale seats from it; `deployment/FR-1524` fetches deps only when the lock moved
    (`seed-each-lane-gate-seat-from-a-warm-build-of-main`). It names no priority or slice for the warm fill.
  - Draft, not on main: land-on-affected-tests-and-prove-main-after, pushed as lane/affgate-1127 (a0fee3987) and being
    reworked on lane/affgate2-1127 (2026-11-27 13:15Z, uncommitted, read only here). Its deployment/FR-1530 starts a
    whole proof of `main` at Nice 19 and CPUWeight 20 nightly and from an idle timer when the five-minute load is
    under 16; its testing/FR-1585 counts every whole-proof red outside a landing's selection as a selection miss. It has
    no shared low-weight slice with its own memory ceiling, no order against other idle work, no repeat runs, and its
    idle test (load under 16) reads a quarter of the 64 vCPUs as busy.
  - Approved: `testing/FR-1083` (`keep-one-flake-ledger-and-owned-quarantines`) records `flake` events from
    `mix gatehouse.flake --repeat N`; nothing starts such runs on its own.
- MEASURED 2026-11-27 10:10Z on 178 by the orchestrator: 16% of the CPU idle while the load rule refused gates
  (`admit-a-gate-run-by-cpu-pressure-and-free-memory`).

## What Changes

- **`deployment/FR-1589`: the idle filler.** On a `check` host the `loop_host` role writes `lagrange-filler.slice`
  (`CPUWeight=10`, `IOWeight=10`, its own `MemoryHigh` and `MemoryMax`) and a timer that every 5 minutes starts the
  first due job, in this order, as a unit of that slice with `Nice=19`: (1) the warm build of FR-552 for a repository
  whose `main` moved; (2) the whole proof of the draft's FR-1530 (nightly, then idle-time), with its selection recall;
  (3) repeat runs of the tests whose files changed on `main` in the last 24 hours through `mix gatehouse.flake --repeat`.
  A job starts only while CPU pressure and free memory pass the bounds of `deployment/FR-1586` and no gate waits.
- **`deployment/FR-1590`: a waiting gate pauses or stops the filler at once.** When `lagrange-lane-gate` would refuse
  or queue a claim on CPU pressure, it freezes `lagrange-filler.slice` and judges the claim again; on memory it stops
  the filler's unit. The filler thaws or restarts after no claim has waited for `lagrange_loop_filler_calm_s`.

## Non-Goals

- What a warm build, a whole proof or a selection miss is: FR-552, FR-553 and the draft above own them; this change
  gives them a slice, an order and a preemption.
- Quarantine of a flaky test found: `testing/FR-1084`.
- Loop hosts. The filler is written only on a `check` host (`size-the-run-slices-by-the-hosts-role`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1589` and `deployment/FR-1590`.

## Metric

- CPU busy share (user and system over non-steal ticks) on 178 over a day: over 85%.
- Seconds a lane-gate claim waits on the host beyond the filler's pause: 0 at the median.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/`: templates for the slice, the timer and service, a
  `files/lagrange-filler` script, defaults, and the claim path of `files/lagrange-lane-gate`.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
