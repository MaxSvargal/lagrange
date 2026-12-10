## Context

The world (`packages/lagrange_loop/lib/lagrange/loop/stand/world.ex:27` `new/3`, `:218` `step/1`, `:712` `check!/2`) ticks the real watch against a bare mirror with the scripted coder. Its fault list is `[:move_main]` (`packages/lagrange_loop/lib/lagrange/loop/stand/world.ex:137`). The simulation suite (`packages/lagrange_loop/test/lagrange/loop/simulation_test.exs`) bounds spend, parks, prompt size and live loops (`coding-loop/FR-307`). The agent seam is `Lagrange.Loop.Agent` (`packages/lagrange_loop/lib/lagrange/loop/agent.ex:56`, `turn/2`).

## Evidence

Incidents that a liveness check over the world would have caught before a host did:
- `call-an-empty-resumed-turn-a-harness-fault`: resumed turns ended in 1.5 s with no output and were judged as stalls, from 2026-12-01.
- `agent-sessions-never-stall-the-loops`: a refused session waited in place and held its slot.
- `stop-a-quiet-test-lane-on-an-idle-seat-and-dump-its-stacks`: a lane hung for an hour until the seat wall.

## Decisions

### D1. Liveness is one check over every run after every tick

A run passes when it is terminal (`landed`, `closed`), or it is parked and its last event names a reason and an owner (`watch`, `person`, `orchestrator`), or its last event is younger than the scenario's `stall_ticks` (default 3). The check reads the loop's store only, the same records a host writes, so a scenario cannot pass on test-only state.

### D2. A fault is a function the world applies at a tick

Each catalog entry is `{name, apply(world) :: world, expect}`. `expect` is the terminal or parked state the run must reach and its reason. Faults on the agent go through `ScriptedAgent` steps (`exit:`, `silent:`, `note: :malformed`, `refused:`). Faults on the host go through the world's stubs: systemd, the mirror's `pre-receive` hook, a disk-free stub and a repo restart.

### D3. Library code inside `lagrange_loop`, compiled in every env

The stand is plain modules under `Lagrange.Loop.Stand`, tier `:internal`. Products already load `lagrange_loop` only in dev and test.

## Risks / Trade-offs

- [The move breaks test imports] -> the move is mechanical, and `simulation_test.exs` and `topology_test.exs` are the only two users (`git grep World`).
- [Slow scenarios] -> each scenario runs one or two changes for at most 12 ticks. The suite guard is 90 seconds.

## Forward review

### Related changes

- Extends `simulate-the-loop-with-a-fake-agent` (`coding-loop/FR-307`, archived). The world's bounds stay.
- Proves `agent-sessions-never-stall-the-loops`, `call-an-empty-resumed-turn-a-harness-fault` and `end-a-dead-or-silent-loop-run-and-free-its-slot`. Their scenarios join the catalog and stay red until those land. That is the metric's baseline, not a block.
- `score-and-tune-the-loop-on-live-runs` depends on this change.

### Options

Two-way door: the stand modules move from `test/support` to `lib` with the same API; moving them back is one rename.

- **Reuse: extend the world in `test/support`.** Rejected: the orchestrator and products cannot call test support, and the owner asked for a stand they can run.
- **A new package `lagrange_loop_stand`.** Wins when a second consumer outside the loop needs the world. Today the world reads `Store.Event`, `Lease`, `Loop`, `Watch` and `Worktree`, so the package would force `lagrange_loop` to export its store. Rejected for now.
- **Modules in `lagrange_loop/lib`.** Chosen. Two-way door: a later package move is a rename.

### Load and time budget

12 scenarios, at most 12 ticks each, scripted agent: under 90 s wall time in the package suite (the existing simulation runs about 40 s).

### Complexity

Liveness is linear in live runs per tick.

### Resource bounds

One scratch directory per scenario, removed at its end. No real agent process.

### Recursion and re-entry

None. A tick never runs the stand.

### Failure and degraded mode

When a fault stub cannot be applied (no `pre-receive` support), the scenario fails, naming the stub. It never passes.

### Security and tenancy

No tenant data, no credentials. Scripted runs only.

### Public interface

`mix lagrange.stand run [SCENARIO...]` and its one-line-per-scenario output; `Lagrange.Loop.Stand.World` as before under a new name.

### Observability

The metric is the count of red liveness scenarios on main, from the suite's results.

Baseline, first run of the catalog on 2026-12-09: 3 of 12 red, each tagged with its open change. `empty_resumed_turn` parks on the partial note's ask instead of retrying in a fresh session (`call-an-empty-resumed-turn-a-harness-fault`). `silent_session` parks on the partial note's ask with no silence reason (`end-a-dead-or-silent-loop-run-and-free-its-slot`). `db_restart` ends the loop `failed` with no reason and no restart (`restart-a-loop-that-crashed-on-the-platform`). The other nine end as declared; `mirror_push_refused` converges with its landing recorded unpushed, and `disk_floor` parks on an orchestrator ask naming the disk. The database restart is modelled as `DBConnection.ConnectionError` raised inside a coder turn, and the disk floor as the gate stub's refused readiness check. An open scenario's test asserts it is still red, so the change that fixes it drops its tag in the same commit.

### Second and third step

Second: live runs, scores and tuning (`score-and-tune-the-loop-on-live-runs`). Third: each new incident adds its fault to the catalog before its fix lands (`reproduce-each-incident-as-a-real-boundary-test`).

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/stand/world.ex:137`,
`packages/lagrange_loop/lib/lagrange/loop/stand/world.ex:712`,
`packages/lagrange_loop/lib/lagrange/loop/agent.ex:56`.
