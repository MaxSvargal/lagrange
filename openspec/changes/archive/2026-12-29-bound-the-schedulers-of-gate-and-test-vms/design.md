## Context

`Gatehouse.Budget.child_env/2` (`testing/FR-908`) appends
`+sbwt none +sbwtdcpu none +sbwtdio none` to `ERL_AFLAGS` and sets
`MIX_OS_DEPS_COMPILE_PARTITION_COUNT`; `Gatehouse.Gates` calls it once
per gate run with no units, `Gatehouse.Tests.Lanes.budget/1` again with
the plan's units, and `mix gatehouse.step` once. The loop starts the gate
VM itself through `Lagrange.Loop.Gate.check/4` (`System.cmd` or `ssh`,
optionally inside a `systemd-run --scope`) and the coder through
`Lagrange.Loop.Agent.CLI.turn/2`, neither with `ERL_AFLAGS`. The limit of
turns at once is `Lagrange.Loop.Limits.limit/1`; the loop host's profile
gives 16 turns to each of two users on 16 cores.

## Measurements

MEASURED 2026-11-14 on the loop host, every loop running, load 110 to
129, `MIX_ENV=test mix test` in `packages/gatehouse_openspec` of a
scratch checkout of `0d7a4bad5`, warm build, order off, on, on, off:

| Arm | Wall | User + sys CPU | All context switches |
| --- | --- | --- | --- |
| off (no `ERL_AFLAGS`) | 121.9 s, 132.2 s | 62.17 s, 60.00 s | 3.59 M, 3.51 M |
| on (`+S 2:2` and busy-wait off) | 114.9 s, 122.8 s | 43.68 s, 44.05 s | 0.71 M, 0.72 M |

Full rows: `docs/measurements/2026.md`, "From the VM schedulers of gates
and tests".

MEASURED 2026-11-15 (task 1.1) on a 14-core macOS machine, not the loop
host (the lane has no access to it), load average 105 to 161 from other
sessions: `ERL_AFLAGS="+S 2:2 +sbwt none +sbwtdcpu none +sbwtdio none"
mix gatehouse.flake PATH --repeat 5` (default `--load 2`, four load
processes) on a worktree of `266418863`.

| Suite | Runs | Result | Wall for five runs |
| --- | --- | --- | --- |
| `packages/lagrange_kernel/test` | 5 | 5 passed, 0 failures | 16 min 33 s |
| `packages/lagrange_engine/test` | 5 | 5 passed, 0 failures | 19 min |

No test failed at two schedulers. The engine command still exited 1 after
its fifth run: `Gatehouse.Tests.Load.stop_load/1` raised `ArgumentError`
from `:erlang.port_close/1` on a load port already closed. It is in the flake tool's cleanup, not in a suite; whether it needs
`+S` was not tried. The
same two suites are to be run on the loop host before the default turns
on there (task 2.2 reads that host).

MEASURED 2026-12-29 (task 2.2) on the loop host now, 178 (64 vCPU, not
the 16 cores of 2026-11-14), every loop's VMs left running, from 00:33
to 00:42 +03:00. `vmstat -n 5 109` (108 samples, the first dropped):
context switches a second mean 148,947, min 63,704, max 243,599; run
queue (`r`) mean 44.3; CPU 32.6% user, 11.4% system, 38.4% idle. Load
average 60.42 at the start, 53.40 at the end.

The flags of the `beam.smp` VMs, read from `/proc/PID/cmdline` before
and after a 20 s window just before that run; the rows count the VMs
alive at both reads:

| `+S` | Busy-wait | VMs | `erts_sched_*` threads | Switches a second |
| --- | --- | --- | --- | --- |
| 8 | off | 5 | 40 | 19,574 |
| 8 | on | 5 | 40 | 5,098 |
| 6 | off | 5 | 30 | 12,124 |
| 3 | off | 1 | 3 | 1,968 |
| none | off | 10 | 640 | 22,094 |

Every reading is under the 300k of 2026-11-14. The load is about half of
that day's 110 to 129 and the host has four times the cores, so the drop
is not the effect of this change alone; the same-host, two-arm rows of
2026-11-14 are what isolate it. The 10 VMs with no `+S` and the 5 with
busy-wait on were not traced to what started them.

## Decisions

### D1. The share is cores over seats, over units, at least two

N = max(2, div(div(online schedulers, seats), units)). Seats come from
`GATEHOUSE_SEATS`, which the loop sets to its turn limit; a gate a
person runs has none and counts one seat, so on a laptop a lane VM gets
the machine over its lanes. The floor is two because one scheduler
leaves ExUnit's async cases and the VM's own IO a single thread, and
only two was measured. On the loop host 16 over 16 (or 32) seats gives
one, so the floor sets 2.

Alternative rejected: a fixed N in the host profile. It goes stale when
the core count or the turn limit changes, and the brief asked for a
derived value.

### D2. One place builds the flags

`Gatehouse.Budget.vm_flags/1` returns the `ERL_AFLAGS` words for given
seats and units; `child_env/2` and the loop both call it, so the
gate VM, its children and the coder's VMs cannot drift apart.
`lagrange_loop` already depends on gatehouse.

### D3. The operator's value is the one the VM started with

The gate VM calls `child_env` more than once and `System.put_env` makes
its own `+S` look like an operator's on the second call. The runner
reads the `ERL_AFLAGS` it started with once (a `:persistent_term`) and
treats a `+S` there as the operator's; a `+S` it wrote itself is
replaced. A `+S` the loop passed in counts as given: the loop already
derived the seat's share.

### D4. The setting

`vm_schedulers:` joins `Gatehouse.Config`'s known keys: `:share`
(default), `:off`, or a positive integer that pins N.
`GATEHOUSE_VM_SCHEDULERS=off` overrides the file for one run or one
loop, so an operator can turn it off without a commit. Off keeps the
busy-wait flags of `testing/FR-908`.

## Risks

- A test that assumes many schedulers (a timing bound, a parallel
  speed-up) slows or fails at two. The first task runs the engine and
  kernel suites at `+S 2:2` under `mix gatehouse.flake` before the
  default turns on; a failure there is fixed at its cause or the share
  stays off for that package's lane.
- A suite that is CPU-bound alone on a quiet machine runs slower at a
  small share. A gate run by hand has no `GATEHOUSE_SEATS`, so this hits
  only seats that share a machine.

## Open Questions

- Seats across users: the host gives 16 turns to dev1 and 16 to dev2,
  and each loop knows only its own limit. Options: (a) each loop's own
  limit (today the floor of two hides the difference on this host);
  (b) a host-wide seat count in the host profile. Recommendation: (a)
  now, (b) when a host has more cores than its seats.
