## Context

`Lagrange.Loop.HostProfile.pool/1` sizes the warm-slot pool from
`profile.slots || profile.lanes || 0`
(`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:293`). A loop
that finds every slot held polls in `Lagrange.Loop.Slot.wait/3`
(`packages/lagrange_loop/lib/lagrange/loop/slot.ex:121`) inside its own
started unit. The turn limit is already derived from the host:
`Lagrange.Loop.Limits.limit/1`
(`packages/lagrange_loop/lib/lagrange/loop/limits.ex:41`) takes the
smaller of the online cores and the run slice's `MemoryMax` (else the
host's memory) over `run_memory`. `Gatehouse.Budget.available/0`
(`packages/gatehouse/lib/gatehouse/budget.ex:197`) reads the memory free
now on Linux and macOS. The loop host role writes `slots` from the
account row into the profile
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:7`).

## Goals / Non-Goals

**Goals:** a pool as large as the host can hold, from the same inputs as
the turn limit plus a measured slot; the profile value as a cap a person
sets on purpose; no started loop that only waits.

**Non-Goals:** changing the turn limit, the load admission, gate slots or
cgroup slices; resizing a slot that is held.

## Decisions

- **D1. One formula, read at each take.** `size = max(1, min(cores,
  floor(M / P)))`, then `min(size, cap)` when the profile sets `slots`.
  `cores` is the online schedulers. `M` is the smaller of the run slice's
  `MemoryMax` (else the host's memory, as `Limits` reads it) and
  `available + P * held`, where `available` is `Gatehouse.Budget.available/0`
  and `held` the slots held now, so a running pool does not shrink itself
  by the memory its own loops use. `P` is D2's per-slot memory. The size
  is read when a loop takes a slot and when the watch decides a start, so
  it grows as memory frees. A smaller size never takes a held slot back;
  slots numbered above the size stay on disk for `Gc`. *Alternative:*
  derive once at converge. Rejected: converge does not know the measured
  slot, and free memory moves.
- **D2. A slot's memory is a run unit's measured peak.** When the watch
  sees a run unit end, it reads the unit's `MemoryPeak` with
  `systemctl --user show` (the call `Limits` already makes for
  `MemoryMax`) and writes it as `peak_memory` on the loop's `loop_ended`
  event, or on the `orphaned` event of `coding-loop/FR-273`. `P` is the
  median of the last 5 recorded peaks of the repository times 1.5,
  rounded up to 0.5 GiB; with fewer than 3 recorded it is `run_memory`
  (default 2 GiB). A host without systemd records nothing and keeps
  `run_memory`. *Alternative:* sample the process tree's RSS as
  `testing/FR-1310` does for gate runs. Rejected for now: the unit's
  cgroup already counts the whole tree, compiles and test databases'
  clients included, for free.
- **D3. Count slots before the start, not inside the unit.** The watch
  counts free slots of the pool (the size less the held `.owner` files)
  before it starts a loop. With none free it starts nothing and the
  change's wait line reads `waiting: warm slots N of N held`.
  `Slot.wait/3` stays for the race between two watches of one checkout.
- **D4. The profile block prints both numbers.** `status` prints `slots:
  9 (derived 9: 16 cores, 27.0 GiB over 3.0 GiB measured from 5 runs;
  cap none; held 7)`. With a cap below the derived value it prints `slots:
  4 (derived 9 ...; cap 4: REASON)` and one `warning:` line naming the
  cap, the derived value and the profile file.
- **D5. Converge refuses a silent cap.** The loop host role computes, from
  the facts it already gathers (`ansible_processor_vcpus`,
  `ansible_memtotal_mb`), the derived size with the default per-slot
  memory. When an account row sets `slots` below that size and names no
  `slots_reason`, the role fails before any task changes the host, naming
  the account, the row's value, the derived size and the two ways out
  (drop `slots`, or add `slots_reason`). With a reason, the template
  writes `slots:` and a `slots_reason:` key, which `HostProfile` accepts
  and `status` prints. *Alternative:* warn and go on. Rejected: a warning
  in a converge log is read by no one, which is how `slots: 4` stood.

## Risks / Trade-offs

- [More slots than the disk holds] -> each slot is one worktree with its
  build; `keep-a-hosts-workspace-under-a-ceiling` keeps the workspace
  under its ceiling and holds new starts at it.
- [A measured peak from a light week sizes too many slots] -> the 1.5
  factor, the free-memory term of D1 at every take, and the load
  admission of `coding-loop/FR-412` before each turn.
- [The existing inventory row `slots: 4` makes the next converge fail]
  -> intended: the refusal says to drop the row's value or name its
  reason; the migration step does it the same day.

## Migration Plan

Deploy the platform first: `status` then prints derived against cap
while the profile still says 4. Then drop `slots` from the loop host's
inventory row (or add `slots_reason`) and converge. Rollback: set
`slots` with a `slots_reason`; the cap holds as today.

## Open Questions

- Should the derived size also stand in for an unset `lanes`? Recommended:
  no, not in this change. `lanes` is the seat target of
  `keep-each-seat-full-of-coding-sessions` and the turn limit already
  bounds starts; D3 makes a target above the pool wait in the watch.
- Converge refusal or warning for a low cap? Recommended: refusal with a
  `slots_reason` way out (D5); the lesson is that a silent cap stood a
  day.

## Reuse record

- `Lagrange.Loop.Limits` (cores, run slice `MemoryMax`, the `systemctl`
  call) for D1 and D2.
- `Gatehouse.Budget.available/0` for free memory.
- The `loop_ended` and `orphaned` events for the peak; no new event.
- The `.owner` files of `Lagrange.Loop.Slot` for the held count.
- The rounding and factor of `testing/FR-1311`
  (`size-local-gate-slots-by-measured-peak`): median of the last 5 times
  1.5, up to 0.5 GiB, the default until 3.
- Considered and not used: `testing/FR-1105` of
  `budget-each-loops-machine-share`, which sizes Gatehouse's gate slots
  from the cgroup, not the loop's warm-slot pool.

## Forward review

### Related changes

- `start-loop-worktrees-from-a-warm-build` (approved, 6 of 10 tasks): owns
  the pool (`coding-loop/FR-447`). Its D2 names
  `budget-each-loops-machine-share` as the source of the size; this lane
  adds `scr/001-size-the-pool-from-the-host.md` to that change, behaviour
  NO, pointing the size at this change. This change depends on it.
- `keep-each-seat-full-of-coding-sessions` (approved): its server profile
  "sets `lanes` to its slots"; with D1 the slots are derived, and its
  `lanes` stays a constant of the profile.
- `budget-host-resources-at-converge` (approved): its converge budget
  counts memory per loop turn; when it lands, D5's facts come from its
  budget file instead of the role's own sum.
- `share-one-capacity-ledger-across-a-hosts-loops`: providers, not slots.
  No interaction.

### Options

Two-way door: a cap with a reason restores any fixed size.

### Load and time budget

One `systemctl show` per ended run unit, one free-memory read per start
decision; both are already made elsewhere per tick.

### Complexity

O(1) per take; O(5) peaks read from the newest events.

### Resource bounds

The pool is bounded by cores and by memory at each take; disk by the
workspace ceiling of `keep-a-hosts-workspace-under-a-ceiling`.

### Recursion and re-entry

None.

### Failure and degraded mode

An unreadable `MemoryPeak` records no peak; an unreadable free memory
takes `M` from the slice or the host's memory alone. The size is never
below 1 unless the profile sets `slots: 0`.

### Security and tenancy

Each account's pool is its own; the peaks are read from its own units.

### Public interface

Profile key `slots` changes meaning from size to cap; new key
`slots_reason`; `peak_memory` on two events; status words. A profile
with `slots` set keeps working, capped.

### Observability

The profile block in `status`, its `warning:` line, and the wait line
of D3.

### Second and third step

Once `budget-host-resources-at-converge` lands, the converge refusal
reads its budget. A later change may derive `lanes` the same way.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:293`,
`packages/lagrange_loop/lib/lagrange/loop/slot.ex:121`,
`packages/lagrange_loop/lib/lagrange/loop/limits.ex:41`,
`packages/gatehouse/lib/gatehouse/budget.ex:197`,
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:7`.
