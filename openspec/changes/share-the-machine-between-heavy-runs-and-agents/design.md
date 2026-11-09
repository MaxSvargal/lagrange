## Context

Related changes, and what each leaves to this one:

- `speed-up-the-dev-loop` (on `lane/speed-plan`, landing before this
  change) owns two guards this change builds on and does not build
  again. Its Decision 8 made light runs wait while a heavy run held
  the lock; the archived `let-light-gate-runs-pass-a-heavy-run` removed
  that, and a light run never waits (`testing/FR-935/S19`). Its Decision 9 caps the
  test lanes of every runner on the machine at the CPU count, one
  loopback port per slot (`testing/FR-901` S5, S6). The `testing/FR-935` delta here is
  written over the living text, which holds those changes.
- `heavy-runs-take-turns` (archived) wrote `Gatehouse.HeavyRun`: one
  listening port, 47047, held by the process doing the work and freed by
  the kernel when it dies, and a JSON record naming the holder. Waiters
  retry `listen/2` every second, so whoever retries first wins.
- `keep-lanes-from-filling-the-disk` adds `Gatehouse.Disk.check/2` and
  `mix gatehouse.disk`; admission reads the same disk check.
- `split-the-testing-capability` moves `testing/FR-935` and
  `testing/FR-901` into `gates`. The deltas sit under `specs/testing/`,
  where the living spec holds both today; whichever change archives
  second moves them (task 5.1), since ids and text do not change.
- `run-a-change-through-a-coding-loop` owns `coding-loop/FR-051`, the
  runner's write-set batching, in `Lagrange.Loop.Batch` and
  `Lagrange.Loop.Tasks`. Lane mode (`coding-loop/FR-127`, `FR-145`) runs
  where the loop does not load, so it cannot call those modules.

### Measurements

- MEASURED 2026-11-06: `sysctl -n hw.ncpu hw.memsize vm.loadavg` on the
  owner's machine while about 15 lanes were live: 14 schedulers, 36 GiB,
  load `{ 43.33 33.97 42.06 }`. The 85 in the proposal is the
  orchestrator's observation from earlier the same day, not a reading
  this design took.
- Not measured yet: one test lane's and one container lane's peak
  resident memory, and an idle agent's cost. Task 1.5 takes them; the
  2 GiB, 4 GiB and 3 GiB defaults below hold until the memory baseline
  has the figures.

## Decisions

### D1. The queue is files beside the one port

The lock stays one port, 47047, so an older gatehouse's holder is still
the holder. The queue is a directory `heavy-queue/` beside the record.
A waiter writes a ticket `<sequence>-<class>-<pid>.json` holding its
pid, the process start time (`ps -o lstart= -p PID`), its label,
directory and class, by a temporary file and `rename`, with a sequence
from the monotonic clock plus the pid so names never collide. Only the
waiter whose ticket is first in service order (all `landing` tickets by
sequence, then all `run` tickets by sequence) among live tickets tries
the port; every other waiter polls. A waiter removes its ticket when it
holds the lock, raises or exits. Any reader drops a ticket whose pid is
not alive or whose start time differs. `--status` reads the record and
the tickets and never calls `hold/2`. Rejected: one lock file with
`flock` (no `flock` in the BEAM without a NIF); a coordinator process (a
daemon to keep alive for a decision a reader makes in a millisecond).

### D2. The machine cap counts memory as well as CPUs

`speed-up-the-dev-loop` Decision 9 counts one slot per CPU. On the
owner's machine that is 14 lanes; at the 2 to 4 GiB a test lane with
its database connection takes, 14 lanes need 28 to 56 GiB of a 36 GiB
machine that also runs agents. The cap becomes `min(cpus, (total -
reserve) / lane_cost)`, at least 1. Total memory, not available memory,
because every runner must compute the same number at the same moment
for one set of slot ports to mean one cap; a runner reading free memory
would size its own cap from a moment the others did not see. The live
free-memory check of `testing/FR-901` still guards each unit's start,
so the total-based cap is the ceiling and the free-memory wait the
floor. Default lane cost: the largest test-lane peak in the memory
baseline, or 2 GiB without one. With the 4 GiB reserve and a 4 GiB
lane, the owner's machine gets 8, not 14 (S7).

Container lanes are bounded by the Docker VM, not the host. A lane of a
tier that runs containers also holds a Docker slot, numbered `vm_memory
/ container_lane_cost` (largest container-tier peak in the baseline, or
4 GiB), at least 1, read from `docker info --format
'{{.MemTotal}}'` once per run. Docker slots are a second port range
beside the machine slots, held by the same mechanism, so two runners
together never put more container lanes in the VM than it holds (S8).
`GATEHOUSE_DOCKER_SLOTS` pins the count, as `GATEHOUSE_MACHINE_SLOTS`
pins the machine cap. When `docker info` fails, the tier that needs
Docker fails today already; the slot count does not hide that.

### D3. Starvation: a bounded wait, then a reserved light slot

Narrowed on 2026-11-09: the archived `let-light-gate-runs-pass-a-heavy-run` removed `yield/1` and `GATEHOUSE_HEAVY_YIELD`, so a light run never waits on a heavy run (`testing/FR-935/S19`). The bounded wait, `GATEHOUSE_LIGHT_WAIT` and `testing/FR-935/S15` and `S16` are dropped; the light slot of `testing/FR-901` stays. The text below is the reasoning as drafted.

The two options were a share no heavy run ever takes (1 slot, or a
quarter of the slots), or a bounded wait after which a light run takes
a reserved slot. Chosen: both halves of the second, with the smallest
reservation. A heavy run's lanes take at most `cap - 1` slots when the
cap is 2 or more, so one slot, the light slot, is never held by a heavy
run. A light run still yields first, as Decision 8 wants, and starts in
the light slot after `GATEHOUSE_LIGHT_WAIT`, default 10 minutes. Only
one light run at a time holds it; a second waits for it.

Why this and not the alternatives:

- A quarter of the slots idles a quarter of the machine during every
  heavy run, including the many hours nobody runs `mix test` beside it.
  One slot costs one lane in 8 (the owner's memory-bound cap) to 14,
  under 13 percent, and only during heavy runs.
- A reserved slot with no wait would run light tests beside every heavy
  run at once, giving back part of what Decision 8 gained: the heavy
  run's lanes would contend with them for the database and the disk.
  The wait keeps Decision 8's benefit for the common case, a heavy run
  that ends within minutes.
- A wait with no reserved slot would, past its bound, run light tests
  on a machine whose every slot the heavy run holds, which is the
  overload Decision 9 prevents. The light slot is what makes the bound
  safe to honour.
- The bound: queued prepush runs were seen to hold the lock for 37
  minutes in a row on 2026-11-06, and an agent iterating on `mix test`
  waited all of it. Ten minutes caps that wait at a fraction of such a
  chain while leaving a single heavy run room to end first. A prepush's
  own length is not measured yet; task 1.5 measures it and sets the
  default to the measured median prepush rounded up if that differs.

With a cap of 1 there is no slot to reserve, so the wait has no bound;
that machine has one core or a pinned cap of 1 and chose serial runs.

### D4. A port that cannot be bound fails at once

`speed-up-the-dev-loop` treats `eaddrinuse` as "held, wait". Every
other `listen/2` error (`eacces`, `eperm` under a sandbox, `emfile`)
means the lock cannot work in this process; waiting would hang and
running would be unguarded, so both are refused: exit 1 with the port,
the error atom and `GATEHOUSE_HEAVY_PORT` named, since moving the port
is the person's fix. A port in use whose listener writes no holder
record within 5 seconds is another program on 47047; the waiter would
wait forever, so it too fails, naming the port and the missing record.
The holder writes its record right after `listen/2` succeeds, so 5
seconds covers a holder caught between the two. The same rule holds for
machine and Docker slot ports.

### D5. Admission is a reading, a cap and a lease

`Gatehouse.Admit.check/1` takes the readings as data (a seam for the
tests) and returns `:ok` or the failed bounds. The load comes from
`sysctl -n vm.loadavg` on macOS and `/proc/loadavg` on Linux. Load and
not idle CPU, because the load average counts the runnable queue over a
minute and so sees a burst a single idle sample misses; the budget keeps
idle CPU for sizing a run, where the opposite holds. Leases are files in
`~/.local/state/gatehouse/agents/`, one per worktree path (its hash as
the name), so a second admit of the same lane rewrites one file. The
agent cost default of 3 GiB is the agent CLI process plus one package
compile; task 1.5 measures it.

### D6. One batching function, moved down

`Gatehouse.OpenSpec.Batches` takes the write-set code from
`Lagrange.Loop.Tasks` (paths in backticks, contract test files and apps
for the task's scenario ids) and the overlap and cap test from
`Lagrange.Loop.Batch`. The loop keeps what only the runner knows: the
model entry and the session budget. `Lagrange.Loop.Batch` calls the
moved function first, so `coding-loop/FR-051`'s tests guard the move.

## Reuse record

- `Gatehouse.HeavyRun` (`hold/2` from `speed-up-the-dev-loop`,
  the record, `holder/1`, `alive?/1`, the state directory and
  `GATEHOUSE_HEAVY_PORT`): extended with the queue and the bind errors.
- The machine slots of `speed-up-the-dev-loop` Decision 9: the memory
  term, the Docker slots and the light slot are inputs to the same
  count and the same ports, not a second mechanism.
- `Gatehouse.Budget` (`inputs/1`, `reserve/1`, the memory baseline) for
  the lane costs and for admission's memory reading;
  `Gatehouse.Disk.check/2` for admission's disk bound.
- `Lagrange.Loop.Batch`, `Lagrange.Loop.Tasks` and
  `Lagrange.Loop.Plan.text/3`: the batching moved down and the dry run
  compared in `coding-loop/FR-150/S4`.
- `mix gatehouse.disk` as the precedent for a yes-or-wait command that
  exits 0 or 75 (`sysexits.h` `EX_TEMPFAIL`).
- Rejected: macOS `launchd` throttling and `taskpolicy` (per process, not
  per machine, and macOS only); a semaphore in the test database (needs
  the database up before a run that may be the one starting it).

## Enforcement

- `testing/FR-935` S10 to S18 and `testing/FR-901` S7 to S10: tests in
  `gatehouse` that spawn real OS processes (as the existing
  `heavy_run_test.exs` does) on ports moved by `GATEHOUSE_HEAVY_PORT`, a
  state directory moved by `XDG_STATE_HOME`, and a bind seam for the
  refused-bind cases.
- `coding-loop/FR-149`: tests over the readings seam and a temporary
  lease directory.
- `coding-loop/FR-150`: tests over fixture changes, one comparing with
  `Lagrange.Loop.Plan`; the skill text by a plugin test, and the
  `prompt_names` step holds that each named task exists.

## Risks / Trade-offs

- [The light slot idles] one machine slot stays free through every heavy
  run with no light run waiting. Accepted for D3's reasons; a pinned
  `GATEHOUSE_MACHINE_SLOTS` of 1 removes it on a machine that wants
  strictly serial runs.
- [Starving `run` waiters] a steady stream of landings could hold the
  lock. Landings are serialized by one lander per repository
  (`land-every-lane-through-one-queue`), so at most one landing per
  repository waits at a time.
- [A waiter that never polls] a stopped (`SIGSTOP`) waiter at the head of
  the queue is alive and blocks it. `--status` names it; a person resumes
  or kills it. Not worth a timeout that would skip a live, slow reader.
- [A slow holder misread as foreign] a holder stalled for 5 seconds
  between `listen/2` and its record makes a waiter exit 1. The waiter's
  message names the port, so a retry follows; a wrong refusal is better
  than an unbounded hang.
- [Load misreads] a load average of 85 may be mostly I/O wait. Admission
  then waits, which is still right: an I/O-bound machine does not finish
  a new agent's compile faster.

## Migration Plan

The queue in `Gatehouse.HeavyRun` with `--status` and `--class`, then the
bind failure rule, then the memory term and the Docker slots of the
machine cap, then the light slot, then the
measurement, then `mix gatehouse.admit`, then the batching move, then
the skill text. Consumers take it with their next gatehouse bump; an
older waiter retries outside the queue meanwhile.

## Open Questions

None open. The proposal's Q1 to Q6 are decided by the orchestrator on
2026-11-06 as it records them; D2 to D4 take Q4 to Q6's answers, and
the tasks follow them.
