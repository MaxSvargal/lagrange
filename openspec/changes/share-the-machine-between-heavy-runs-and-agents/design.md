## Context

Related changes, and what each leaves to this one:

- `heavy-runs-take-turns` (archived) wrote `testing/FR-935` and
  `Gatehouse.HeavyRun`: one listening loopback port, 47047, held by the
  process doing the work and freed by the kernel when it dies, a JSON
  record beside it naming the holder, and a second port (47048) for the
  turns of a run's container scenarios. Waiters retry `listen/2` every
  second, so whoever retries first after a release wins.
- `protect-the-dev-machine` adds the Docker disk floor after the lock and
  makes `mix host.rehearse` take a turn (`testing/FR-1008`). Both keep
  working: the floor runs after a slot is held, the rehearsal takes a
  slot.
- `run-fewer-quieter-gates-within-a-budget` and the archived
  `bound-the-gate-and-test-load` own `Gatehouse.Budget.plan/2`.
  `keep-lanes-from-filling-the-disk` adds its disk bound and `mix
  gatehouse.disk`; admission reads the same disk check.
- `split-the-testing-capability` moves `testing/FR-935` into the new
  `gates` capability and says new gate requirements take `gates/FR-NNN`
  ids. So `gates/FR-002` is written under `specs/gates/`. `testing/FR-935`
  is modified under `specs/testing/`, where the living spec holds it
  today, and this change does not wait for the split: whichever archives
  second moves the delta (task 5.1), since the requirement's id and text
  do not change in the move.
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
- Not measured yet: a prepush's peak resident memory and CPU share on this
  machine. Task 1.4 takes them; the constants 6 schedulers and 8 GiB per
  slot are placeholders until then.

## Decisions

### D1. Slots are ports; the queue is files

Slot k (0-based) is port `47047 + 2k`; the Docker turn is port 47048,
the port a run's inner turns used before. A slot's holder is whoever
listens on its port, as now, so the kernel still frees a dead holder's
slot and no file decides ownership. Slot 0 on 47047 means an older
gatehouse's holder is seen as a slot holder, and an older gatehouse's
inner turns on 47048 share the new Docker turn, which is the
conservative outcome.

The queue is a directory `heavy-queue/` beside the records. A waiter
writes a ticket `<sequence>-<class>-<pid>.json` holding its pid, the
process start time (`ps -o lstart= -p PID`), its label, directory and
class, by a temporary file and `rename`, with a sequence from the
monotonic clock plus the pid so names never collide. The waiter whose
ticket is first in service order (all `landing` tickets by sequence,
then all `run` tickets by sequence) among live tickets tries the free
slots; every other waiter only polls. A waiter removes its ticket when it
holds a slot, raises or exits. Any reader drops a ticket whose pid is
not alive or whose start time differs. Rejected: one lock file with
`flock` (no `flock` in the BEAM without a NIF); a coordinator process
(a daemon to keep alive for a decision a reader makes in a millisecond).

### D2. The count is from totals, the share is from the count

`hw.ncpu` or `System.schedulers_online/0` and the total memory are the
same for every process on the machine, unlike idle CPU or free memory,
so two processes that read the count at the same moment agree. The
machine file `~/.local/state/gatehouse/heavy-slots` overrides it, for a
person who knows better; the variable route was rejected because each
shell would hold its own value. `Gatehouse.Budget.plan/2` gets `slots:`
in its inputs and divides the schedulers and the total memory by it
before the existing idle and available caps apply, so the result never
exceeds today's plan.

### D3. Docker work takes one machine-wide turn

`turn/2` keeps its name and becomes the Docker turn. Called inside a run
it holds the turn and not a second slot; called alone it queues for a
slot first, then the turn. This keeps the Docker VM's peak as
`testing/FR-935` promised while two suites run side by side.

### D4. Admission is a reading, a cap and a lease

`Gatehouse.Admit.check/1` takes the readings as data (a seam for the
tests) and returns `:ok` or the failed bounds. The load comes from
`sysctl -n vm.loadavg` on macOS and `/proc/loadavg` on Linux. Load and
not idle CPU, because the load average counts the runnable queue over a
minute and so sees a burst a single idle sample misses; the gates keep
idle CPU for sizing a run, where the opposite holds. Leases are files in
`~/.local/state/gatehouse/agents/`, one per worktree path (its hash as
the name), so a second admit of the same lane rewrites one file. The
agent cost default of 3 GiB is the agent CLI process plus one package
compile; task 1.4 measures it.

### D5. One batching function, moved down

`Gatehouse.OpenSpec.Batches` takes the write-set code from
`Lagrange.Loop.Tasks` (paths in backticks, contract test files and apps
for the task's scenario ids) and the overlap and cap test from
`Lagrange.Loop.Batch`. The loop keeps what only the runner knows: the
model entry and the session budget. `Lagrange.Loop.Batch` calls the moved
function first, so `coding-loop/FR-051`'s tests guard the move.

## Reuse record

- `Gatehouse.HeavyRun` (`hold/2`, `turn/2`, the record, `holder/1`,
  `alive?/1`, the state directory and `GATEHOUSE_HEAVY_PORT`): extended,
  not replaced.
- `Gatehouse.Budget` (`inputs/1`, `plan/2`, `reserve/1`, `available/0`)
  for the share and for admission's memory reading;
  `Gatehouse.Disk.check/2` from `keep-lanes-from-filling-the-disk` for
  the disk bound.
- `Lagrange.Loop.Batch`, `Lagrange.Loop.Tasks` and
  `Lagrange.Loop.Plan.text/3`: the batching moved down and the dry run
  compared in `coding-loop/FR-150/S4`.
- `mix gatehouse.disk` as the precedent for a yes-or-wait command that
  exits 0 or 75 (`sysexits.h` `EX_TEMPFAIL`).
- Rejected: macOS `launchd` throttling and `taskpolicy` (per process, not
  per machine, and macOS only); a semaphore in the test database (needs
  the database up before a run that may be the one starting it).

## Enforcement

- `testing/FR-935` and `gates/FR-002`: tests in `gatehouse` that spawn
  real OS processes (as the existing `heavy_run_test.exs` does) on ports
  moved by `GATEHOUSE_HEAVY_PORT` and a state directory moved by
  `XDG_STATE_HOME`.
- `coding-loop/FR-149`: tests over the readings seam and a temporary lease
  directory.
- `coding-loop/FR-150`: tests over fixture changes, one comparing with
  `Lagrange.Loop.Plan`; the skill text by a plugin test, and the
  `prompt_names` step holds that each named task exists.

## Risks / Trade-offs

- [Slots raise the peak] two prepush runs at once use more memory than
  one. The share in D2 halves each run's lanes, so two runs use about
  what one used; the count's memory term keeps 8 GiB per slot.
- [Starving `run` waiters] a steady stream of landings could hold every
  slot. Landings are serialized by one lander per repository
  (`land-every-lane-through-one-queue`), so at most one landing per
  repository waits at a time.
- [A waiter that never polls] a stopped (`SIGSTOP`) waiter at the head of
  the queue is alive and blocks it. `--status` names it; a person resumes
  or kills it. Not worth a timeout that would skip a live, slow reader.
- [Load misreads] a load average of 85 may be mostly I/O wait. Admission
  then waits, which is still right: an I/O-bound machine does not finish
  a new agent's compile faster.

## Migration Plan

The queue and slots in `Gatehouse.HeavyRun` behind a count of 1 (no
behaviour change), then the derived count, then the Docker turn, then the
plan's share, then `--status` and `--class`, then `mix gatehouse.admit`,
then the batching move, then the skill text. Consumers take it with
their next gatehouse bump; slot 0 keeps them compatible meanwhile.

## Open Questions

None open. The proposal's Q1 to Q3 were decided by the orchestrator on
2026-11-06 as the proposal records them, and the tasks follow those
answers.
