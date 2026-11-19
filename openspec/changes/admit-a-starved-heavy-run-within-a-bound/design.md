## Context

A heavy run is a ticket of `Gatehouse.HeavyRun.Queue`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`), started at enqueue
as a runner, a user unit `gatehouse-heavy-ID` in `heavy.slice`, or a
`nohup` process where `systemd-run --user` fails
(`Gatehouse.HeavyRun.Queue.Runner.launch/2`). Each runner polls every
second under the queue lock (`wait_seat/2`, `admit/3`, `admit_local/3`):

1. only the oldest admissible ticket (`next/1`) may go;
2. `Seat.over(Seat.load(), ceiling)` refuses while the one-minute load is at
   or over `load_per_cpu x CPUs` (`testing/FR-1348`), writing the reason into
   the ticket's `waiting` field, which `status` prints;
3. `HeavyRun.admit/1` takes a heavy seat or answers `:busy`.

Nothing else ends step 2's wait. The light admissions on the same machine
are each bounded differently:

| Admission | Reads | Bound on dev1 (16 CPUs) | Holds while |
|---|---|---|---|
| heavy queue (`testing/FR-1348`) | one-minute load | 24 | always |
| gate slot pool (`testing/FR-1181`, `testing/FR-1348`) | one-minute load | 24 | a slot is held |
| coding-loop turn (`coding-loop/FR-412`) | one-minute load net of steal | 32, 16 while a `lagrange-prepush-*` unit is active (`coding-loop/FR-413`) | a turn runs |
| lane-gate precommit claim (`deployment/FR-370`) | one-minute load | idle-core floor | always |
| turn's own `mix test` | nothing | none | never |

Between 24 and 32 light work starts and heavy work does not, and a running
turn's test processes take whatever frees. The queue's own tickets keep
their place whatever happens to the process that enqueued them: `tend/2`
marks only a running ticket whose runner is gone as `lost`, and relaunches a
runner for the head when it has none.

## Measurements

- Observed 2026-11-19 19:58 on dev1 by the orchestrator: no holders; queue
  entry 1 `mix gatehouse.step package_surface --all` waiting 51 min with
  `waiting: load 24.27 over ceiling 24`; entry 2 `tree_guards` with its
  client killed and no live process; one-minute load between 19 and 26; 32
  `beam.smp` processes of dev1.
- Not explained by the source: a one-minute load that fell to 19 should
  have admitted entry 1 within a second, since its runner polls every
  second. Either the load did not go under 24 at any of its polls, or entry
  1's runner was not polling (a dead runner leaves its last `waiting` text
  in the ticket). Task 1.1 reads which, before any code. If the runner was
  dead, a runner that dies with its enqueuer (the `nohup` fallback inside a
  stopped unit's cgroup) is the first cause, and task 1.1 records it as a
  finding for this change's D3.
- `starve_after_s` and `abandon_after_s` are not measured. Task 1.1 reads
  the waits of the last week's tickets on dev1 (`enqueued` to `admitted`,
  kept 7 days) and a two-hour trace of both load figures.

## Decisions

### D1. Aging counts only the wait the load causes

A ticket gets `load_wait_since` the first time the ceiling keeps it back
while it is the head and `HeavyRun.admit/1` would find a seat (checked
seat by seat and taking none, as `HeavyRun.waits?/0` checks them), and
loses it on admission, cancel,
or when another ticket becomes the head. Time waiting on a busy seat or an
`--after` run is not starvation by light work and does not count
(`testing/FR-1408/S4`). Aged is `now - load_wait_since >= starve_after_s`.

Two stages, because each alone fails: holding light work alone does not
bound the wait (running turns and their tests are never held), and
admitting over the ceiling alone runs a heavy run into an overload that
`testing/FR-1349` then reruns. So at `starve_after_s` light work holds and
the load usually falls under the ceiling; at `2 x starve_after_s` the run is
admitted anyway. The wait is bounded by `2 x starve_after_s` plus a seat.

Enforcement: `test/gatehouse/heavy_aging_test.exs` (`testing/FR-1408/S1`,
`S2`, `S4`, `S5`) with a load file under `GATEHOUSE_LOADAVG` and a fake
clock through the queue's existing `now` reads.

### D2. The aged run is published as a file with a refresh time

The runner that holds an aged ticket writes `aged.json` in its queue
directory (`id`, `load_wait_since`, `refreshed`) at most every 15 s while
aged, and removes it at admission or cancel. `Gatehouse.HeavyRun.Queue.aged/0`
reads every `queue-*/aged.json` of the account's state directory and drops
one refreshed more than 60 s ago, so a dead runner's file stops holding
light work within a minute. Readers: the gate slot pool
(`priv/mix/gate_slot.exs`, which cannot alias gatehouse modules, reads the
JSON itself), `Lagrange.Loop.HostProfile.reading/0` (adds `aged:` beside
`proof:`, through `Gatehouse.HeavyRun.Queue.aged/0`, since lagrange_loop
depends on gatehouse), and `lagrange-lane-gate` (reads the file's fields
with `sed`, its mtime with `stat`).

Rejected: asking `mix gatehouse.heavy status` from each reader (a Mix boot
per check), and a socket held by the runner (the shell entry cannot read
one).

Enforcement: `testing/FR-1408/S3`, `coding-loop/FR-605/S3` and
`deployment/FR-449/S1`.

### D3. Waiters are pids with a start time

`Queue.wait/2`, the waiting half of `mix gatehouse.heavy -- CMD`, adds
`{pid, started}` to the ticket's `waiters` under the lock when it starts and
removes it when it returns; `started` is field 22 of `/proc/PID/stat` on
Linux and `ps -o lstart= -p PID` elsewhere, so a reused pid does not count
(`testing/FR-1410/S5`). `tend/2` gains one rule: a `queued` ticket with
`waited: true` and no live waiter, whose `last_waiter_at` is older than
`abandon_after_s`, is cancelled through `cancel_locked/3` with the note, so
the cancel path, its exit code and its log line stay one
(`testing/FR-1325`, `testing/FR-1355`). `enqueue` alone never sets `waited`
(`testing/FR-1410/S3`).

The grace keeps `gates/FR-059/S2` true once that change lands: a waiter
killed by its shell's timeout and started again within the grace keeps the
ticket's place.

Enforcement: `test/gatehouse/heavy_abandon_test.exs` (`testing/FR-1410/S1`
to `S5`) with OS processes killed with `SIGKILL`.

### D4. The five-minute average is the admission figure

`Seat.load/0` returns the five-minute average and `Seat.loads/0` both
figures; `Seat.Sampler` and the overload sampling of `testing/FR-1349` call
`Seat.one_minute/0`. The kernel's five-minute average is an exponential
average over the same run-queue samples, available on Linux and macOS with
no state of ours. In one minute it closes about 1 - e^(-1/5), a fifth, of
the gap to the current run queue, where the one-minute figure closes about
two thirds, so a burst of test processes moves it far less.

Rejected: a median of our own samples (state per process, nothing to read
before the first sample); PSI `cpu some avg60` (Linux only, and a second
scale against a ceiling in load units); the fifteen-minute average (too
slow to see the load fall after a hold).

Enforcement: `test/gatehouse/heavy_load_window_test.exs`
(`testing/FR-1409/S1` to `S3`), `gate_slot_test.exs` (`S4`).

### D5. The loop halves its bound, once

`LoadAdmission.admit?/3` divides the bound by 2 when `reading.proof or
reading.aged`, never by 4, and its hold text names the aged run. This
reuses the `coding-loop/FR-413` path rather than a new hold kind.

Enforcement: `test/lagrange/loop/load_admission_aged_test.exs`
(`coding-loop/FR-605/S1` to `S3`).

### D6. The lane-gate entry reads the same two facts

After it takes a seat and before the bundle, the entry reads field 2 of
the load file for a heavy claim, and for a precommit claim the aged file of
D2 under `${XDG_STATE_HOME:-$HOME/.local/state}/gatehouse/queue-*/`. A
refused precommit releases its seat as any busy exit does, and the Mac's
offload then runs the precommit locally (`testing/FR-1247`).

Enforcement: `test/loop_host_lane_gate_aged_test.exs`
(`deployment/FR-449/S1` to `S3`) with the stubs of
`loop_host_lane_gate_test.exs`.

## Thresholds

- `starve_after_s`: 900 s until task 1.1. Set to the 90th percentile of the
  last week's load-kept waits on dev1 that ended by a dip, rounded up to
  5 minutes, at least 600 s; the hard bound is twice that.
- `abandon_after_s`: 300 s, the lane-gate orphan time of
  `deployment/FR-446`, so a lane's rerun after an agent's timeout finds its
  ticket.
- Publication refresh 15 s, stale after 60 s.

## Prior Art

- `coding-loop/FR-412/S3`: an idle loop is never starved, a floor of one.
  The gate slot pool's "no slot held" rule and `deployment/FR-449/S2` take
  the same floor.
- `testing/FR-1299/S2` and `coding-loop/FR-459/S3`: aging by a count of
  bypasses; here by time, since the light work is outside the queue.
- `gates/FR-057/S2`: a starvation age among queue waiters, default 600 s.
  When that change lands, `seat: [starve_after_s:]` and
  `heavy: [starve_after_s:]` should be one setting (open question 3).
- `deployment/FR-446`: an orphan time before a run without a client is
  stopped; D3 takes its shape and its 300 s.
- `testing/FR-1350`: the Mac pulls dev1's head when it would finish first;
  aging is still needed when no other seat is free or reachable.

## Reuse Record

- `Gatehouse.HeavyRun.Queue`: `tend/2`, `cancel_locked/3`, `mark/4`,
  `next/1` and `status/0` extended; no second queue.
- `Gatehouse.HeavyRun.Seat`: `load/0`, `over/2`, `ceiling/1` kept as the
  one reading of the ceiling; `Seat.Sampler` moves to the one-minute call.
- `Gatehouse.HeavyRun.Queue.Tickets.alive?/1`: the cmdline match stays for
  runners; waiters use the start time, since their cmdline need not name
  the id.
- `Gatehouse.GateSlot` hold reason (`priv/mix/gate_slot.exs:1138`): one
  more reason beside the load one.
- `Lagrange.Loop.LoadAdmission` and `HostProfile.reading/0`: one more field.
- `lagrange-lane-gate`'s busy exit 75 and its `awk` load read.
- Searched and not reused: `Gatehouse.Budget` (units inside a run),
  `Gates.Overload` (inside an admitted run), `HeavyRun.Turns` (container
  scenarios), `LagrangeHost.LoopConnections` (connections, not load).

## Enforcement

The five new test files above, each with a `# protects:` header, and
`gate_slot_test.exs` run in
`mix precommit` of their packages. The tests of `testing/FR-1348`
(`heavy_seat_test.exs`, `gate_slot_test.exs`) stay green unchanged except
where a fixture load file has one field, which task 2.1 gives a second.
On dev1, task 5.1 reads one aged admission end to end.

## Risks

- The five-minute average lags: it shows an admitted run's load minutes
  late, so a second free seat could admit a second heavy run into a load
  the first is raising. The heavy seat count bounds it, as it does today
  with a one-minute lag. Open question 2.
- Holding light work slows the lanes and turns of the account for up to
  `starve_after_s`. Running work is never stopped, and the hold ends at the
  admission.
- A runner that dies while aged leaves `aged.json` for up to 60 s. Readers
  ignore it after that.
- An admission over the ceiling can make a step fail on load; the overload
  rerun of `testing/FR-1349` catches that once per gate run.
- The abandon pass needs some process over the queue. The head's runner
  polls every second; with no runner alive, the next `status`, `wait` or
  enqueue runs it.

## Open Questions

1. Which stage first, and is the hard bound needed? Options: (a) hold light
   work at `starve_after_s`, admit over the ceiling at twice it, as written;
   (b) only admit over the ceiling at `starve_after_s`; (c) only hold light
   work. Recommended: (a). (c) leaves the wait unbounded while running turns
   keep the load up, and (b) admits into an overload every time.
2. Should an admission by load wait one settle interval after the previous
   one on the same seat, since the five-minute figure lags? Options: (a) no,
   the seat count bounds it; (b) 60 s. Recommended: (a) now; (b) if task
   5.1 sees two heavy admissions within a minute push the load over 1.5 x
   the ceiling.
3. One setting with `gates/FR-057`'s starvation age? Options: (a)
   `heavy: [starve_after_s:]` now, folded into `seat: [starve_after_s:]`
   when `admit-every-gate-run-through-one-seat` lands; (b) wait for that
   change. Recommended: (a), so dev1 is not starved meanwhile.
4. Should the coding loop's bound (2.0 per core) come down to the heavy
   ceiling (1.5 per CPU)? Options: (a) not in this change, the aged hold
   covers the starving case; (b) align now. Recommended: (a), and revisit
   with task 1.1's trace of how often the load sits between the two.
5. Should the hold reach another account's loop on the same host (RESHER's
   `resher` account on dev1)? Options: (a) no, each account's queues hold
   its own light work; (b) publish into a host-wide directory the role
   creates. Recommended: (a) now; (b) once both accounts' loops run on dev1
   and task 1.1's trace shows the other account's turns in the load.
