## Why

On 2026-11-19 twelve Lagrange loops on the loop host (16 cores, 32 GB)
waited about a day in `Lagrange.Loop.Slot.wait/3`
(`packages/lagrange_loop/lib/lagrange/loop/slot.ex:121`) at load 8, half
the cores idle. Observed by the orchestrator, not a timed measurement;
task 4.1 records it as `MEASURED`.

The pool held 4 warm slots because the host profile said `slots: 4`. The
pool's size is the profile's `slots`, else its `lanes`, a constant either
way (`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:293`). The
loop host role writes that value from the account's inventory row
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:7`),
so a hand edit on the host is reverted by the next converge.

The text already asks for more. `coding-loop/FR-447`
(`start-loop-worktrees-from-a-warm-build`) says the pool is "sized by the
host's seat budget", and that change's design D2 names
`budget-each-loops-machine-share` as the source of the budget. That
change sizes cgroup slices and gate slots, not the warm-slot pool, so no
text or code derives the pool from the host. The turn limit already does
(`coding-loop/FR-321`,
`packages/lagrange_loop/lib/lagrange/loop/limits.ex:41`): the smaller of
the cores and the run memory over `run_memory`. On this host that gives
16, and the watch started 12 loops into 4 slots.

## What Changes

- **The pool size is derived from the host (`coding-loop/FR-581`).** The
  size is the smaller of the online cores and the memory the pool may use
  over the measured memory of one slot, at least 1. The memory the pool
  may use is the smaller of the run slice's limit (else the host's
  memory) and the memory free now plus what the held slots reserve. The
  profile's `slots` becomes a cap: the size is the smaller of the cap and
  the derived value, and `slots: 0` keeps cold worktrees as today.
- **A slot's memory is measured (`coding-loop/FR-582`).** Each loop run
  unit records its peak memory when it ends. One slot reserves the median
  peak of the last 5 recorded runs times 1.5, rounded up to 0.5 GiB;
  `run_memory` stays the reservation until 3 runs are recorded.
- **The watch starts no loop into a full pool (`coding-loop/FR-583`).**
  While every slot is held, a startable change waits in the watch with
  `waiting: warm slots N of N held`; no unit is started to wait inside
  `Slot.wait/3`.
- **`status` shows derived against cap (`coding-loop/FR-584`).** The
  profile block prints the size, the derived value with its inputs
  (cores, memory, per-slot memory measured or default), the cap and the
  slots held, and one `warning:` line while the cap is below the derived
  value.
- **Converge never lowers the pool silently (`deployment/FR-439`).** The
  loop host role refuses, before any change, an account row whose
  `slots` is below the size the host's cores and memory give with the
  default per-slot memory, unless the row names `slots_reason`. The
  reason is written into the profile beside the cap and printed by
  `status`.

## Non-Goals

- The turn limit (`coding-loop/FR-321`) and the load admission
  (`coding-loop/FR-412`, `coding-loop/FR-523`): unchanged; the pool now
  follows the same inputs.
- The seat target of `keep-each-seat-full-of-coding-sessions`
  (`coding-loop/FR-561`): a seat's `lanes` target above the pool size
  waits on the pool as any start does.
- Gate slots (`size-local-gate-slots-by-measured-peak`) and cgroup
  slices (`budget-each-loops-machine-share`): this change reads the run
  slice's limit and sizes nothing else.
- The host inventory of the loop host. Its row's `slots: 4` stays a cap
  until a person drops it or gives a reason; the refusal says which.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-581` to `coding-loop/FR-584` (added).
- `deployment`: `deployment/FR-439` (added).

## Metric

- Loop-hours spent waiting for a warm slot while the host's load was under
  its cores: about 288 (12 loops for about 24 h) on 2026-11-18 to 19
  (observed; task 4.1 records it as `MEASURED`). Target: 0 loop-hours
  waiting inside a started unit.
- Slots in the pool against the derived value: 4 of 16 on the loop host.
  Target: equal, or a `slots_reason` printed.

## Impact

- `lagrange_loop`: `Lagrange.Loop.HostProfile` (`pool/1` derives the
  size), `Lagrange.Loop.Limits` (the shared inputs), `Lagrange.Loop.Slot`
  (free-slot count for the watch), `Lagrange.Loop.Watch` (no start into a
  full pool), the runner's `loop_ended` event (`peak_memory`),
  `Lagrange.Loop.Status` (the profile block).
- `lagrange_host`: the `loop_host` role's account tasks and
  `host_profile.exs.j2` (the cap, its reason and the refusal).
- `gatehouse`: `Gatehouse.Budget.available/0` reused for free memory, no
  change.
- No resource module.
