## Why

On 2026-11-06 one orchestrator ran about 15 coding agents on one Mac
across Lagrange, RESHER and Axonn, beside a second orchestrator and a
Molecule run. The orchestrator observed a one-minute load average of 85
on 14 cores, and a reading taken while this change was drafted still
showed 43 (MEASURED 2026-11-06, `sysctl -n vm.loadavg`, 14 schedulers,
36 GiB). Two gaps let it happen:

- **The heavy-run lock has one slot and no queue.** `testing/FR-935`
  lets one heavy run hold the machine at a time. A busy machine with
  several lanes ready to hand back then waits on one run, so
  orchestrators worked around it with a hand-made hold file that nothing
  else read, and runs started outside the lock. Waiters race for the port
  every second, so the run that waited longest is not the next one, and a
  landing waits behind any lane's prepush.
- **Nothing admits an agent.** The number of agents is set by hand in each
  orchestrator. Each agent compiles and runs its package suites, so 15 of
  them overload the machine whatever the heavy-run lock does, and two
  orchestrators cannot see each other's agents.

## What Changes

- **Slots instead of one lock (`testing/FR-935`, modified).** The machine
  has N heavy-run slots, each still a listening loopback port the kernel
  frees when its holder dies. N comes from the machine's schedulers and
  total memory (`gates/FR-002`), or from one machine-wide file a person
  writes. Waiters queue first come, first served, in one machine-wide
  queue, and a waiter of class `landing` goes before every waiter of class
  `run`. A ticket whose process died is dropped by the next reader. Docker
  work (a Molecule scenario, an image build) also takes the machine's one
  Docker turn, so the Docker VM still sees one at a time.
- **A run plans within its slot (`gates/FR-002`).** A run that holds one
  of N slots sizes its lanes with `Gatehouse.Budget.plan/2` over at most
  1/N of the schedulers and of the memory, so N runs started together do
  not each take the whole machine.
- **`mix gatehouse.heavy --status`** prints the slots, their holders, the
  Docker turn and the queue, as text or JSON. It replaces the hand-made
  hold file.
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

- Pausing or killing a running agent or run. Admission decides only
  whether to start one; a held slot is never taken from its holder.
- Limiting a single agent's own `mix test` while it iterates. That is
  below the bar of a heavy run; admission bounds how many agents iterate.
- A daemon. Every reader decides from the ports, the queue files and the
  machine's readings at the moment it asks.
- Scheduling across machines.
- Changing the loop runner's own concurrency (`lanes` in its settings,
  `coding-loop/FR-126`). The runner may call `mix gatehouse.admit`, but
  that is its own change.

## Metric

- One-minute load per scheduler during a multi-orchestrator day: 6.1
  observed (85 on 14); target at most 1.5 at every admitted start.
- Heavy runs started outside the slots: unknown today, at least the hand
  file's; target 0, since `--status` lists every holder.
- Landing waits behind a non-landing run that queued later: possible
  today; target 0.

## Risks and decided questions

- **Q1. What slot count fits this machine?** The derived count is the
  smaller of schedulers over 6 and (total memory less 8 GiB) over 8 GiB,
  at least 1: 2 here. The per-run figures are placeholders until task
  1.4 measures a prepush's peak. Decided (orchestrator, 2026-11-06):
  ship the formula, let a person pin the count in the machine file, and
  replace the constants with the measurement.
- **Q2. Should admission count only load, or also the heavy-run queue?**
  Decided (orchestrator, 2026-11-06): load, memory, disk and leases
  only. A queue that is long but whose holders are idle (a prepush
  waiting on a test DB) would otherwise block agents that could run.
- **Q3. Should a consumer on an older gatehouse take part?** It takes
  port 47047 only. Decided (orchestrator, 2026-11-06): slot 0 is that
  port, so an older holder counts as one slot and an older waiter waits
  for slot 0; no consumer must bump first.
- Risk: pid reuse makes a dead ticket look alive. A ticket holds the pid
  and its start time, and both must match.
- Risk: the load average lags a burst by tens of seconds. Admission
  starts at most one agent per call and the skill re-asks after each
  start, so a burst admits one agent too many at worst.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: modifies `testing/FR-935`, which the living testing spec
  holds until `split-the-testing-capability` moves it to `gates`.
- `gates` (new here unless `split-the-testing-capability` archives
  first): adds `gates/FR-002`.
- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-149` and `coding-loop/FR-150`.

## Impact

- `packages/gatehouse`: `Gatehouse.HeavyRun` (slots, queue, classes,
  Docker turn), `Gatehouse.Budget.plan/2` (slot share), `mix
  gatehouse.heavy` (`--status`, `--class`), a new `Gatehouse.Admit` and
  `mix gatehouse.admit`.
- `packages/gatehouse_openspec`: a new `Gatehouse.OpenSpec.Batches`
  holding the write-set rule moved from `Lagrange.Loop.Batch` and
  `Lagrange.Loop.Tasks`, and `mix gatehouse.openspec.batches`.
- `packages/lagrange_loop`: `Lagrange.Loop.Batch` and `Tasks` call the
  moved function.
- `packages/lagrange_host`: `LagrangeHost.Molecule.run/4` and `mix
  host.rehearse` take the Docker turn.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`.

## Consumers

- RESHER, Axonn, Reelsberry: their `mix prepush`, `mix test.lanes` and
  Molecule runs take a slot instead of the one lock once they bump
  gatehouse; until then they hold slot 0. Cost: none to adopt. Escape
  hatch: the machine file `heavy-slots` holding `1` restores one run at a
  time.
