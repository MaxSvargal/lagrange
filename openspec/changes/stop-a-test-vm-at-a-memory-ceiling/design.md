## Context

`Gatehouse.Capped` runs each source rule and gate step in a process
with `max_heap_size` and kill (`verification/FR-904`: 1 GB a rule, 4 GB
a step, `GATEHOUSE_HEAP_CAP` for both) and samples the step's peak
(`verification/FR-905`). `Gatehouse.Tests.Watch` kills a lane's OS
process tree past `GATEHOUSE_LANE_RSS_CAP` (4 GB), but only for lanes
`mix gatehouse.lanes` starts (`testing/FR-904`). `Gatehouse.Budget`
reads free memory to decide how many units run at once.

Every package's and `ops`' `test/test_helper.exs` calls
`Gatehouse.Tests.Recorder.attach/0`, directly or through
`LagrangeTestKit.start/1` (its private `record/0`), and
`mix gatehouse.lanes` fails a lane whose helper does not
("each helper starts ExUnit without Gatehouse.Tests.Recorder.attach()").

## Measurements

MEASURED 2026-11-10 on the owner's Mac (36 GB RAM, 14 cores, 1-minute
load about 72 from other lanes), `mix test` per package with a probe
loaded through `ERL_AFLAGS` into every VM (child VMs included) that
sampled every 100 ms the VM's `:erlang.memory(:total)` and the largest
`total_heap_size` of any one process; peak RSS from `/usr/bin/time -l`:

| Suite | Peak total | Peak one-process heap | Peak RSS | Watchdog on |
|---|---|---|---|---|
| `gatehouse` (782 cases, and about 300 child VMs) | 550 MB | 77 MB | 608 MB | no |
| `lagrange_kernel` (stopped by a load timeout in test loading) | 572 MB | 77 MB | 655 MB | yes |
| `lagrange_engine` (804 cases) | 868 MB | 230 MB | 1484 MB | yes |
| `gatehouse_openspec` (621 cases, 50 child VMs) | 653 MB | 86 MB | 707 MB | yes |
| largest child VM (`mix test` in a fixture, `rebar3 compile`) | 273 MB | 83 MB | | |

No suite came within a ninth of the 8 GB ceiling, and no process
within a seventeenth of the 4 GB heap cap; with the watchdog on, no VM
halted and no process was killed by the cap (the runs' failures were
60 s timeouts and sandbox ownership errors under the load).

One sample of `:erlang.memory(:total)` took 1.8 to 3 ms under that
load; at 500 ms it costs under 1 % of one scheduler. `sysctl -n
hw.memsize` at start took 85 to 380 ms under the load. Listing the
largest of 20 000 processes, done once at the halt, took 65 ms.

## Decisions

### D1. One watchdog process per VM, sampling the total every 500 ms

`:erlang.memory(:total)` covers process heaps, binaries, ETS and code,
which a per-process heap cap cannot see. One unlinked process,
registered as `Gatehouse.Ceiling`, priority high and with no heap cap
of its own, samples it every 500 ms. `start/1` checks once in the
caller too, so a VM already over the ceiling halts before it does any
work; a second `start/1` in the same VM starts no second watchdog.

### D2. The message names what the VM runs

Over the ceiling it prints one block to stderr: the total and the
ceiling in MB with `GATEHOUSE_VM_CEILING`, the VM's plain arguments
(`mix test ...`) and working directory, `processes`, `binary` and `ets`
in MB, and the five processes holding the most memory, each with its
`:proc_lib` label (ExUnit labels a test's process `{Module, :"test
name"}`), else its registered name, else its initial call. It does not
walk `$callers` to name a `Task` by its test: the `owner_lookup_confined`
source rule keeps that walk in `Lagrange.Owner`, which `gatehouse`
does not depend on. Then it halts with status 137, the status
`Gatehouse.Tests.Watch` reports for a lane it killed.

### D3. The default ceiling is the smaller of 8 GB and a quarter of RAM

Lanes run several test VMs side by side, and `Gatehouse.Budget` plans
2 GB a lane. A quarter of RAM keeps four VMs at their ceiling inside
the machine; 8 GB is nine times the largest measured peak (868 MB, see
Measurements), so a suite has room to grow, and a fifth of the 41 GB a
runaway reached. The heap cap stays the step cap of 4 GB, seventeen
times the largest measured process heap (230 MB). On the owner's
36 GB Mac the ceiling is 8 GB; on a 16 GB machine 4 GB. RAM comes from
`Gatehouse.Budget.total/0` (`sysctl hw.memsize`, `/proc/meminfo`),
made public; unknown RAM gives 8 GB. `GATEHOUSE_VM_CEILING` (MB)
overrides it for a run.

### D4. The test bootstrap is `Gatehouse.Tests.Recorder.attach/0`

It is the one call every suite already makes, and a gate already
enforces it, so no helper changes and a new package is reached on its
first lane. It starts the watchdog with `heap: true`: the default
`max_heap_size` of every process spawned after it is
`Gatehouse.Capped.cap(:step)` (4 GB, `GATEHOUSE_HEAP_CAP`) with kill
and the error-logger report, which names the killed process. A test
process killed this way fails as `:killed` under its own name, and the
VM goes on. Processes spawned with their own `max_heap_size`
(`Gatehouse.Capped`) keep theirs.

### D5. The gate runner starts it in `mix gatehouse.run`

`mix precommit` and `mix prepush` are aliases of `mix gatehouse.run`,
so its `run/1` starts the watchdog first, without the heap default:
`Gatehouse.Capped` already caps every step it runs, and the runner's
own processes are small.

### D6. The env read stays in the module

`GATEHOUSE_HEAP_CAP` and `GATEHOUSE_LANE_RSS_CAP` are read where they
are used (`Gatehouse.Capped.cap/1`, `Gatehouse.Tests.Watch.cap/0`), and
`packages/gatehouse/lib/**` is `os_env_exempt` in `.gatehouse.exs`; the
package rule on a Config module concerns `Application` env, which this
change does not read. `Gatehouse.Ceiling.ceiling/0` reads
`GATEHOUSE_VM_CEILING` the same way.

## Reuse record

- The heap cap value and its env var come from `Gatehouse.Capped.cap/1`.
- RAM comes from `Gatehouse.Budget`, which already reads it to plan.
- The bootstrap is the existing `Gatehouse.Tests.Recorder.attach/0`
  call; `LagrangeTestKit` reaches it through its existing `record/0`.

## Enforcement

`verification/FR-1179` scenarios in
`packages/gatehouse/test/gatehouse/ceiling_test.exs`, run by
`package_tests`. S1 to S4 spawn a child VM with the test VM's code
path and a small ceiling or heap cap; S5 reads the watchdog and the
heap default of the suite's own VM and runs the gate task in a child
VM at a 1 MB ceiling.

## Risks

- A suite that legitimately needs more than its ceiling halts.
  The message names the ceiling and `GATEHOUSE_VM_CEILING`.
- A test process that legitimately builds a heap past 4 GB is killed;
  `GATEHOUSE_HEAP_CAP` raises it, and it raises the gate steps' cap too.
- Memory outside the VM (a port program, a child OS process) is not
  counted; `Gatehouse.Tests.Watch` covers a lane's process tree.
- `ops/test/gates/old_names_test.exs` sets a 25 000 000-word default
  for one test and restores the previous one in `on_exit`; it now
  restores this change's default.

## Open Questions

None.
