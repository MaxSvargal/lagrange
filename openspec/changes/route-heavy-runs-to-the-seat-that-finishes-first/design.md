## Context

See proposal.md, Why. Today each seat has a heavy-run queue of tickets in a
directory under `flock` (`Gatehouse.HeavyRun.Queue`, `testing/FR-1239`); the
seats are loopback ports (`testing/FR-935`) with host seats shared by every
product on a machine (`testing/FR-1231`). Two transports already reach dev1
from the Mac: `lagrange-prepush BRANCH SHA` over ssh for a sha the mirror
holds (`Gatehouse.Handback.Host`, `testing/FR-1211`), and a git bundle of the
working tree piped to `lagrange-lane-gate REPO` for a precommit
(`Gatehouse.GateSlot.Offload`, `testing/FR-1247`, `deployment/FR-370`). The
Mac can reach dev1; dev1 cannot reach the Mac. Load is read three ways today:
`/proc/loadavg` and `sysctl -n vm.loadavg` in `priv/mix/gate_slot.exs`,
`Lagrange.Loop.HostProfile.reading/0` for loop turns (`coding-loop/FR-412`),
and the idle-core floor in `lagrange-lane-gate`.

## Goals / Non-Goals

**Goals:** one decision per heavy run, made from measured durations and the
live load of every seat; no red verdict that an overloaded machine caused;
no idle seat beside a queue it would finish first; nothing a caller polls or
retries by hand.

**Non-Goals:** see proposal.md. Also no central scheduler daemon and no new
dependency.

## Decisions

- **D1. The seat is the unit, and it reports itself.** A new
  `Gatehouse.HeavyRun.Seat` owns the seat's name (`heavy: [seat:]`, else the
  short host name), CPUs, load reader, ceiling, history and report. The load
  reader moves out of `gate_slot.exs` into `Seat.load/0` (Linux
  `/proc/loadavg`, else `sysctl -n vm.loadavg`); `gate_slot.exs` runs before
  compile, so it keeps a copy of the two-line reader and a test pins both to
  the same answer. CPUs on Linux are the lower of `System.schedulers_online/0`
  and the cgroup's `cpu.max`, as `testing/FR-1105` reads it. The report is
  `mix gatehouse.heavy seat --json`; a remote seat's report is the same task
  run over `ssh -o BatchMode=yes -o ConnectTimeout=10 HOST` in the
  repository's base checkout on the host, cached 30 s by the asker.
  *Alternative:* a status file each seat writes. Rejected: it is stale by
  construction, and the asker needs the queue as of now.

- **D2. History is a TSV per seat, beside the queue.** `Seat.record/2`
  appends `kind, seconds, exit, load_max, at` to
  `state_dir/gatehouse/seat-history.tsv` at each run's end, under the queue
  lock, and keeps the last 200 rows per kind. Tickets are pruned after 7 days
  (`@keep_s`), so they cannot be the history. The cold fallback to
  `gate_run` events (`Gatehouse.Catches`, already holding `seconds` and
  `status`) means the first routing after this lands already sees the Mac's
  777 to 786 s and dev1's 111 min. A median of 5 green rows tolerates one
  overloaded outlier in five (S1 of `testing/FR-1346` has one).

- **D3. Route at the head of the queue, not at enqueue.** The admitter
  already runs at every enqueue and every exit. When a ticket becomes the
  oldest admissible one, `Seat.route/2` collects the reports and computes
  each seat's expected finish time: held runs' remaining time (at least 60
  s, so an overrun is not counted as free) and queued runs' durations placed
  greedily onto the seat's heavy seats, earliest free first, plus the run's
  own duration there, plus the measured transport for a remote seat. The
  lowest wins. Deciding late uses the freshest load and queue; a run routed
  at enqueue would carry a stale guess for its whole wait. FIFO order is
  kept: only the head is routed, and the next ticket becomes the head as soon
  as the head starts anywhere.

- **D4. A remote run is a local ticket.** A ticket routed to dev1 becomes
  `routed` with `seat: dev1`; its runner snapshots the tree as
  `Offload.snapshot/0` does (a commit outside every branch, the index and the
  stash untouched), bundles it over the newest base the mirror holds, pipes
  it to `ssh HOST lagrange-lane-gate REPO GATE`, streams the output into the
  ticket's log and writes the exit. The transport seconds (start to the
  host's seat line) are recorded as kind `transport` in the local history.
  `wait`, `status` and `cancel` need no change beyond the new state's name.
  *Alternative:* `lagrange-prepush BRANCH SHA` over the mirror
  (`Gatehouse.Handback.Host`). Rejected for routing: it needs the sha pushed,
  and a lane agent never pushes; the hand-back keeps that path.

- **D5. The ceiling is load per CPU, read at start.** `heavy:
  [load_per_cpu:]`, else `GATEHOUSE_LOAD_PER_CPU`, else 1.5, read once when
  the admitter or gate process starts; a change takes effect on the next
  start, which keeps one run's decisions consistent. 1.5 is the owner's
  figure: on 14 CPUs it is 21, below the 40 to 65 at which steps failed on
  2026-11-17. Over the ceiling the head is routed elsewhere or waits; an
  admitter pass runs on every enqueue and exit and, while the head waits on
  load, every 30 s from the runner that holds the head (the runner already
  reads its ticket every second, `@poll_ms`).

- **D6. The same ceiling bounds gate slots.** `Gatehouse.GateSlot` takes a
  new slot only under the ceiling unless the pool is empty, so at least one
  lane always progresses; `Offload.loaded/2` compares with the ceiling in
  place of the CPU count. This is the cap on lanes running gates on the Mac
  at once: under load the count falls to what the machine can hold, and the
  rest wait or move to dev1. *Alternative:* a fixed count of gate lanes.
  Rejected: the count that is safe depends on what else runs.

- **D7. The gate samples load; a red step under overload reruns once.**
  `Gatehouse.Gates.main/3` starts a linked sampler that reads `Seat.load/0`
  every 15 s into an ETS table; each `Result` gets `load_max` over its own
  span. A failed step with `load_max` over the ceiling is handed to
  `Gatehouse.Gates.Overload.rerun/3` before the gate reports it: it picks the
  seat with the lowest load per ceiling among those under ceiling (the same
  seat counts, if it has calmed), runs `mix gatehouse.step NAME --all` there
  (locally, or through `lagrange-lane-gate REPO step:NAME`), and returns the
  final result. Green is `%Result{status: :environment, kind: :overload}`
  with both readings in its message; the verdict rule at `packages/gatehouse/lib/gatehouse/gates.ex:1140`
  treats that kind as passed, so the pass is recorded. The owner asked for
  "environment, never hidden": the report line, the `step_overload` event
  and the verdict's note all carry it. Other steps keep running meanwhile.
  *Alternative:* rerun the whole gate. Rejected: that is what agents do by
  hand today and it is what costs the time.

- **D8. The Mac drives both directions.** dev1 cannot open a connection to
  the Mac, so the pull runs on the Mac: at each admitter pass, and from a
  `launchd` user agent `gatehouse-heavy-pull` every 120 s that `mix
  gatehouse.heavy seat --install` writes (idempotent: it rewrites the plist
  only when its content differs). The pass reads dev1's report, and for the
  head-most ticket of this repository whose local expected finish is lower,
  runs `ssh HOST mix gatehouse.heavy claim ID --by mac`; dev1 marks it
  `claimed` with a lease. The Mac fetches the sha from the `server` remote,
  runs the command in a throwaway worktree (as `mix gatehouse.handback`
  does), renews the lease every minute and settles with the exit and log. A
  green gate's pass is written on dev1 by `settle` as an imported pass row
  with `from:mac` (the fourth column of `mix gatehouse.passed.import`).

- **D9. A lapsed lease is a queued ticket.** dev1's admitter returns a
  `claimed` ticket whose lease is older than 5 minutes to `queued` at its
  first place, so a Mac that sleeps or loses its network costs at most 5
  minutes and no run. A settle that arrives after that is refused; the Mac's
  result is kept in its own log and named in the line it prints.

- **D10. Only repositories that name a seat are routed.** Routing and pull
  read `heavy: [seats:]` from the repository's own `.gatehouse.exs`
  (default: the `handback: [host:, repo:]` seat, when present). Axonn names
  none and so is never sent to dev1; dev1's lane-gate refuses a repository
  with no `lane-gate-REPO.env` (exit 2) as a second guard.

## Edge cases

- **Both seats over their ceiling:** the head waits on the seat with the
  lowest load per ceiling and starts on whichever falls under first.
- **A seat report that fails mid-route:** that seat is skipped for this pass
  (`testing/FR-1347/S3`); the next pass asks again.
- **The Mac sleeps with a routed run:** the ssh session drops, dev1's unit
  ends with the session (lane-gate runs attached), the local ticket ends
  `lost`, and the waiter gets 75 as for any lost run.
- **Overload on the rerun seat too:** the rerun is the step's final result;
  no second rerun.
- **A step that cannot run alone** (`mix gatehouse.step` refuses it): the
  red stands, with a line naming that the step has no single run.
- **Concurrent pullers** (two Mac checkouts): `claim` is under dev1's queue
  lock, so one wins and the other gets exit 2.
- **Clock skew between seats:** leases and elapsed times are computed on the
  seat that owns the ticket, never across machines.

## Reuse record

- `Gatehouse.HeavyRun.Queue` tickets, lock, admitter and runner
  (`testing/FR-1239` to `FR-1241`): states `routed` and `claimed` are added,
  nothing replaced.
- `Gatehouse.HeavyRun.waits?/0` (`testing/FR-1318`) for `lagrange-prepush`'s
  enqueue decision.
- `Gatehouse.GateSlot.Offload` snapshot, base and bundle (`testing/FR-1247`)
  for D4, moved into a module both the offload and the router call.
- `lagrange-lane-gate` seats, mirror fetch and idle-core refusal
  (`deployment/FR-370`) for the remote side.
- `Gatehouse.Catches` `gate_run` and `gate_step` events for the cold history
  and the `load_max` field; `Gatehouse.Gates` `:environment` results and
  report lines (`testing/FR-1059`).
- `mix gatehouse.step` for the single-step rerun.
- `mix gatehouse.passed.import` row shape for the pass of a pulled run.
- `Lagrange.Loop.HostProfile.reading/0` was considered for the load reader
  and not reused: gatehouse cannot depend on `lagrange_loop`.
- Buildkite and Nomad place by expected completion the same way (list
  scheduling onto the earliest free worker); no library is needed for two
  seats.

## Enforcement

Each rule is code in gatehouse or the `loop_host` role, graded by the
scenarios in `contract.yaml`: the router, the ceiling and the pull by
`heavy_route_test.exs`, `heavy_seat_test.exs`, `heavy_pull_test.exs`; the
overload rerun by `gates_overload_test.exs`; the gate slot ceiling by
`gate_slot_test.exs`; the host side by `loop_host_lane_gate_test.exs` and
`loop_host_prepush_queue_test.exs`.

## Risks / Trade-offs

- [A history polluted by load makes a seat look slow forever] -> the median
  of 5 and the ceiling together: runs started under the ceiling dominate the
  history, and an overloaded seat stops taking new runs.
- [A machine loaded by agents, not gates, never admits a heavy run] -> the
  run goes to the other seat; with both over, it waits and `status` says why.
  This trades a wait for a random red, which the owner chose.
- [The ssh report costs seconds on every head] -> cached 30 s, and only the
  head is routed.
- [`ENVIRONMENT (overload)` passes hide a real load-dependent bug] -> the
  `step_overload` event counts per step; a step with repeated overload passes
  is visible in the flake rate of `testing/FR-1085`.

## Open question for the owner

- **D3 against "both seats stay busy".** With the measured medians (Mac 790
  s, dev1 6660 s), the second of two queued prepushes finishes sooner by
  waiting for the Mac (about 2160 s) than by starting on idle dev1 (about
  6660 s). Option A (recommended, specified): the expected finish time
  decides, so dev1 idles in that case and every run ends sooner; "no seat
  idles" holds for every run that would finish earlier on the idle seat,
  which is what the pull adds. Option B: an idle seat under its ceiling always
  takes the head, even when it finishes later. Option B keeps both seats busy
  and lengthens that run by about 4500 s.
