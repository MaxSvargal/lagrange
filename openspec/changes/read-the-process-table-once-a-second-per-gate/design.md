## Context

Three samplers in one gate VM walk the whole process table:

| Sampler | Clock | Read | Live |
|---|---|---|---|
| `Gatehouse.StepCpu` (`testing/FR-1388`) | 500 ms (`packages/gatehouse/lib/gatehouse/step_cpu.ex:15`) | every `/proc/<pid>/stat` in a spawned process (`packages/gatehouse/lib/gatehouse/step_cpu.ex:213-217`, `packages/gatehouse/lib/gatehouse/step_cpu.ex:273-282`) | while any step runs |
| `Gatehouse.Gates.Yield` (`testing/FR-1313`) | 1 s cadence (`packages/gatehouse/lib/gatehouse/gates/yield.ex:23`) | `ps -A -o pid=,ppid=,ni=` (`packages/gatehouse/lib/gatehouse/gates/yield.ex:157-158`) | while the lane pool holds or queues a lane |
| `Gatehouse.Tests.Watch`, one per lane (`testing/FR-904`, `testing/FR-1242`) | 1 s (`packages/gatehouse/lib/gatehouse/tests/watch.ex:11`) | `ps -A -o pid=,ppid=,rss=,time=` (`packages/gatehouse/lib/gatehouse/tests/watch.ex:116-117`) | while its lane runs |

Each then descends from its own roots through the parent links. The
kernel offers no cheaper way to find a tree's members here: there is no
`/proc/<pid>/task/<tid>/children` (Evidence).

## Decisions

### D1. One reading, many readers

`Gatehouse.ProcTable` is a process started with the first subscriber in a
VM and stopped with the last. Once a second it reads `/proc/<pid>/stat` for
every pid, with the parser `StepCpu.stat/2` already has, extended to
niceness (field 19) and RSS (field 24, in pages times the page size), and
keeps the reading with its monotonic time. A subscriber asks for "a reading
no older than 1 s"; a request inside the second gets the kept one. Off
Linux it falls back to one `ps -A -o pid=,ppid=,ni=,rss=,time=`, so the
`ps` branches of the three samplers merge into one.

- `StepCpu` keeps its 500 ms tick for its BEAM part and takes the OS part
  from the shared reading, so at most one table read a second serves it.
- `Yield.tree/1` and `Watch.usage/1` take the reading and descend as today.

Alternative rejected: lowering each sampler's clock. Seven reads become
three or four, and the RSS kill gets slower; one shared read at 1 s keeps
the kill's latency and costs less.

Alternative rejected: a host-wide sampler shared by every gate VM. It needs
a socket or file and a lifetime outside any gate; the per-VM one is enough
for the measured cost.

### D2. Kill latency

A lane's `Watch` loop wakes each second as today and reads the shared
reading, which is at most 1 s old, so a lane past its cap is killed at most
about 2 s after the allocation instead of about 1 s. `testing/FR-904` names
no latency; `testing/FR-1538/S2` bounds it at 3 s.

## Evidence

MEASURED 2026-11-23 on 130.17.17.61 (16 cores, load average 45 to 50),
read only:

| What | Figure | How |
|---|---|---|
| Processes on the host | 863 | `ls /proc \| grep -c '^[0-9]'` |
| Ten `ps -A -o pid=,ppid=,rss=,time=` | 0.616 s wall, 0.111 s user, 0.415 s sys | `time` loop, `nice -n 19` |
| Ten reads of every `/proc/<pid>/stat` | 0.519 s wall, 0.032 s user, 0.454 s sys | `time` loop of `cat /proc/[0-9]*/stat` |
| `/proc/self/task/<tid>/children` | absent | `ls` |

So one full read costs about 52 to 62 ms of CPU, almost all of it in the
kernel.

From the audit run of 2026-11-23 on the same host (read only): a BEAM loop
doing `StepCpu`'s scan took 53 ms per scan over 823 processes; live gate VMs
issued 1,841 to 3,177 read syscalls a second, which fits two or more full
scans a second; four of eight live `mix test` VMs were lane children of a
runner VM.

From `~/orch/perf-platform-1123.md` (MEASURED 2026-11-23): loop precommits
since 2026-11-15 took 107.8 h green and 172.3 h red, about 35 gate-hours a
day.

ESTIMATED: `StepCpu` alone, 2 reads a second over 35 gate-hours, is about
3.9 core-hours a day; the sweeper and four lane watches add 5 reads a second
for the suite part, about half the gate time, about 4.8 core-hours. One
shared read a second over the same 35 gate-hours is about 1.9 core-hours,
so about 6 to 7 core-hours a day are freed on a host whose load is three
times its cores, where CPU time is other runs' wall time.

## Reuse record

- `StepCpu.table/0`, `StepCpu.stat/2` and its `clock_tick`: become the
  shared reader's parser.
- The descent of `Yield` and `Watch`, unchanged.

## Enforcement

- `testing/FR-1538/S1` to `S3` in
  `packages/gatehouse/test/gatehouse/proc_table_test.exs`.
- `step_cpu_test.exs`, `gates_yield_test.exs` and the `Watch` tests in
  `lanes_test.exs` stay green.

## Risks / Trade-offs

- **A process that lives under a second** between two readings is not seen
  by `Watch` or `Yield`; it was not seen by today's 1 s samplers either.
  `StepCpu` counts the CPU of an exited child through its parent's
  `cutime`, as today.
- **A slow reading** under heavy load delays every subscriber equally; the
  request takes the kept reading while a new one is in flight.
