## Why

On 2026-11-06 one orchestrator ran about 15 coding agents on one Mac
across Lagrange, RESHER and Axonn, beside a second orchestrator and a
Molecule run. The orchestrator observed a one-minute load average of 85
on 14 cores, and a reading taken while this change was drafted still
showed 43 (MEASURED 2026-11-06, `sysctl -n vm.loadavg`, 14 schedulers,
36 GiB). Two gaps let it happen:

- **Heavy runs wait in no order.** `testing/FR-935` lets one heavy run
  hold the machine at a time, and waiters retry the port every second,
  so the run that waited longest is not the next one and a landing waits
  behind any lane's prepush. Orchestrators worked around it with a
  hand-made hold file nothing else read.
- **Nothing admits an agent.** The number of agents is set by hand in each
  orchestrator. Each agent compiles and runs its package suites, so 15 of
  them overload the machine whatever the heavy-run lock does, and two
  orchestrators cannot see each other's agents.

`speed-up-the-dev-loop` (on `lane/speed-plan`, landing first) made
light runs wait while a heavy run holds the lock (its Decision 8, since
removed by the archived `let-light-gate-runs-pass-a-heavy-run`) and caps test lanes across the machine at the
CPU count (`testing/FR-901` S5 and S6, its Decision 9). This change
builds on those and adds only what they lack: the order in which heavy
runs are served, the admission of agents, which are not test lanes and
which neither guard sees, and the gaps in the two guards themselves. A
cap of one lane per CPU lets 14 lanes start on a 36 GiB machine that
holds about 8, and takes no account of the Docker VM; a light run waited
for as long as heavy runs kept queueing, 37 minutes on 2026-11-06,
before light runs stopped waiting; and a lock port that cannot be bound is read as held, so
the caller waits forever.

## What Changes

- **Heavy runs are served in order (`testing/FR-935`, modified over
  `speed-up-the-dev-loop`'s text).** Waiters for the one heavy-run lock
  queue machine-wide, first come, first served, and a waiter of class
  `landing` goes before every waiter of class `run`. A queued waiter
  whose process died, or whose pid was reused, is dropped by the next
  reader. `mix gatehouse.heavy --status` prints the holder and the queue
  and replaces the hand-made hold file. The lock still admits
  `GATEHOUSE_HEAVY_RUNS` runs at a time.
- **A heavy run leaves one slot (`testing/FR-901`).**
  A heavy run's lanes take at most the machine cap less one, so one
  slot, the light slot, is never held by a heavy run. A light run never
  waits on a heavy run (`testing/FR-935`, as the archived
  `let-light-gate-runs-pass-a-heavy-run` left it); the bounded wait and
  `GATEHOUSE_LIGHT_WAIT` this change once proposed are dropped.
- **A lock that cannot work fails visibly (`testing/FR-935`,
  `testing/FR-901`).** Any bind error but "in use", and a listener on
  the port that writes no holder record within 5 seconds, make the
  caller exit 1 at once with the port and the reason. It never runs
  unguarded and never waits forever.
- **The machine cap counts memory (`testing/FR-901`).** The cap is the
  smaller of the CPUs and total memory less the reserve over one lane's
  cost (baseline peak, default 2 GiB). Lanes of tiers that run
  containers also hold a Docker slot, numbered from the Docker VM's
  memory over one container lane's cost (default 4 GiB);
  `GATEHOUSE_DOCKER_SLOTS` pins it.
- **`mix gatehouse.admit` (`coding-loop/FR-149`).** It answers whether one
  more agent may start: the one-minute load per scheduler, available
  memory, free disk above the hand-back floor, and the live agent leases
  on the machine against a cap from schedulers and memory. Exit 0 records
  a lease for the lane; exit 75 says what to wait for. Leases are
  machine-wide, so two orchestrators see each other's agents, and a lease
  ends when its worktree is gone, on `--release`, or after its hours.
- **Lane mode batches like the runner (`coding-loop/FR-150`).** `mix
  gatehouse.openspec.batches` prints the batches the runner's write-set
  rule (`coding-loop/FR-051`) forms, through the one function both use.
  The orchestrator starts one agent per batch, never one per task, and
  only after `mix gatehouse.admit` says yes.

## Non-Goals

- Anything `speed-up-the-dev-loop` owns: the machine slots shared by every
  runner (`testing/FR-901` S5, S6), and each run's budget
  (`testing/FR-901` S1 to S4). This change keeps their text and
  scenarios, and adds to the count and the wait only.
- The canary's silence and the Molecule key backstop, which amend the
  same plan's Decisions 6 and 7; they are
  `report-what-the-canary-and-molecule-keys-miss`.
- Heavy-run slots sized from cores and memory. An earlier draft of this change
  added heavy-run slots sized from cores and memory, a per-slot share of
  each run's budget and a machine-wide Docker turn; with light runs
  waiting and lanes capped machine-wide those duplicate guards that
  `speed-up-the-dev-loop` already builds, and are dropped. The living `GATEHOUSE_HEAVY_RUNS` (default 1)
  is the only count of heavy runs.
- Pausing or killing a running agent or run. Admission decides only
  whether to start one; a held lock is never taken from its holder.
- A daemon. Every reader decides from the port, the queue files and the
  machine's readings at the moment it asks.
- Scheduling across machines.
- Changing the loop runner's own concurrency (`lanes` in its settings,
  `coding-loop/FR-126`). The runner may call `mix gatehouse.admit`, but
  that is its own change.

## Metric

- One-minute load per scheduler during a multi-orchestrator day: 6.1
  observed (85 on 14); target at most 1.5 at every admitted start.
- Heavy runs started outside the lock: unknown today, at least the hand
  file's; target 0, since `--status` lists the holder and every waiter.
- Landing waits behind a non-landing run that queued later: possible
  today; target 0.

## Risks and decided questions

- **Q1. What slot count fits this machine?** Decided (orchestrator,
  2026-11-06) as a derived count of heavy-run slots; superseded on the
  same day when this change was folded into `speed-up-the-dev-loop`,
  which keeps one heavy run at a time and caps test lanes at the CPU
  count. No heavy-run slot count remains; the lane cap gains a memory
  term instead (Q5).
- **Q2. Should admission count only load, or also the heavy-run queue?**
  Decided (orchestrator, 2026-11-06): load, memory, disk and leases
  only. A queue that is long but whose holders are idle (a prepush
  waiting on a test DB) would otherwise block agents that could run.
- **Q3. Should a consumer on an older gatehouse take part?** Decided
  (orchestrator, 2026-11-06): yes, unchanged. The lock stays port 47047,
  so an older gatehouse's holder is the holder; an older waiter retries
  outside the queue and may overtake it, which is today's behaviour.
- **Q4. A reserved light share, or a bounded wait?** Decided by the
  orchestrator, 2026-11-06: both halves of the second, one reserved slot
  used only after a 10-minute wait. A quarter of the slots would idle a
  quarter of the machine through every heavy run; a reserved slot with
  no wait gives back what Decision 8 gained; a wait with no reserved
  slot would overload a machine whose every slot is held. Design D3 has
  the reasoning. Narrowed on 2026-11-09: light runs no longer wait at
  all (`testing/FR-935/S19`), so only the reserved slot remains.
- **Q5. Total or available memory for the cap?** Decided by the
  orchestrator, 2026-11-06: total, so every runner computes the same cap
  at once; the live free-memory check of `testing/FR-901` still gates
  each start.
- **Q6. What does a lock port that cannot be bound do?** Decided by the
  orchestrator, 2026-11-06: exit 1 at once with the port and the reason,
  both for a refused bind and for a foreign listener; never run
  unguarded, never wait without end.
- Risk: pid reuse makes a dead waiter look alive. An entry holds the pid
  and its start time, and both must match.
- Risk: the load average lags a burst by tens of seconds. Admission
  starts at most one agent per call and the skill re-asks after each
  start, so a burst admits one agent too many at worst.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: modifies `testing/FR-935` and `testing/FR-901` over the
  text `speed-up-the-dev-loop` gives them, which the living testing spec
  holds until `split-the-testing-capability` moves them to `gates`.
- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-149` and `coding-loop/FR-150`.

## Impact

- `packages/gatehouse`: `Gatehouse.HeavyRun` (the queue and its classes),
  the bind errors, the machine cap's memory term, Docker slots
  and light slot, `mix gatehouse.heavy` (`--status`, `--class`), a new
  `Gatehouse.Admit` and `mix gatehouse.admit`.
- `packages/gatehouse_openspec`: a new `Gatehouse.OpenSpec.Batches`
  holding the write-set rule moved from `Lagrange.Loop.Batch` and
  `Lagrange.Loop.Tasks`, and `mix gatehouse.openspec.batches`.
- `packages/lagrange_loop`: `Lagrange.Loop.Batch` and `Tasks` call the
  moved function.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`.

## Consumers

- RESHER, Axonn, Reelsberry: their heavy runs queue in order once they
  bump gatehouse, and wait as today until then. Cost: none to adopt.
  Escape hatch: a heavy run has no reason to skip the queue.
  `GATEHOUSE_MACHINE_SLOTS` and `GATEHOUSE_DOCKER_SLOTS` pin the caps
  when the derived counts misjudge a machine.
