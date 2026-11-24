## ADDED Requirements

### Requirement: `coding-loop/FR-844` - a run on a slow server is handed to a lane on the local harness at a turn boundary

A hand-off SHALL happen only after a turn has ended and before the next starts. It SHALL write the worktree's uncommitted changes to the run's keep ref as the reaper does, push the ref to the product's canonical mirror with `--force-with-lease`, start a lane on the local harness host named by `loop: [hand_to_lane:]` with `mix gatehouse.lane.start`, on a branch at that ref, in a worktree from that host's fetch cache and its warm slot of the run's lock key (else a cold build), with a brief holding the run's handoff prompt and remaining tasks, a lane taking one run only, park the run as `handed_to_lane` naming the lane, and only then free the server worktree. A hand-off SHALL NOT copy `_build`, `deps` or agent session files between hosts. When any step before the lane's agent starts fails, the run SHALL continue on its server.

#### Scenario: uncommitted work arrives in the local lane {#coding-loop/FR-844/S1}
- **GIVEN** a run on server `s1` whose worktree holds an uncommitted edit after a turn, a local harness host `l1` with a warm slot of the run's lock key, a scratch canonical mirror, and recording `ssh` and `lane.start` scripts standing for both hosts
- **WHEN** the runner hands the run off
- **THEN** the canonical mirror's keep ref holds the edit, the lane's branch on `l1` points at that ref, the lane's brief names the run's remaining tasks, no command copied `_build`, `deps` or `~/.claude` between the hosts, the run is `handed_to_lane`, and the `s1` worktree is freed after the lane started

#### Scenario: a refused lane keeps the run on its server {#coding-loop/FR-844/S2}
- **GIVEN** the setup of S1 with `l1`'s disk below its floor
- **WHEN** the runner hands the run off
- **THEN** no lane starts, the next turn starts on `s1` in the same worktree, and the run log names the refusal

### Requirement: `coding-loop/FR-845` - only measured slowness hands a run off

When `loop: [hand_to_lane: HOST]` is set, the watch SHALL ask for a hand-off of a running run only when all hold: its server's projected load per core was over the server's ceiling at three readings spanning at least 10 min, or its last two turns each took over twice the product's median turn wall time; `HOST` is not the server and its projected load per core is lower than the server's by at least 0.5; `HOST` admits a lane (disk floor, an account of the pool signed in there and not held, its lane count under its limit); the run has been on its server at least 30 min and was never handed off; the product has had fewer than two hand-offs in the last 24 h; and the product's measured hand-off cost (the median of its last 5, else 480 s) is under a quarter of the run's expected remaining turn time (its median turn time times its remaining tasks). The run log SHALL name the rule that held a run that was not handed off.

#### Scenario: a lasting overload with a clear gain hands off {#coding-loop/FR-845/S1}
- **GIVEN** a run on `s1` for 40 min, `s1` over its ceiling at readings 0, 5 and 10 min, `l1` lower by 1.2 per core and admitting a lane, a hand-off cost of 300 s and 3 remaining tasks at a median turn of 900 s
- **WHEN** the watch ticks
- **THEN** it asks for a hand-off to `l1`

#### Scenario: a short spike, a busy local host, a high cost or one host does not hand off {#coding-loop/FR-845/S2}
- **GIVEN** the setup of S1 changed one way at a time: `s1` over its ceiling at two readings only; `l1` lower by 0.3 per core; a hand-off cost of 900 s; two hand-offs of the product in the last 24 h; `hand_to_lane` naming `s1` itself
- **WHEN** the watch ticks in each case
- **THEN** it asks for no hand-off, and the run log names the rule that held it

### Requirement: `coding-loop/FR-846` - the remote loop starts only on the person's word

No watch, reaper, hand-off or lane hand-back SHALL start, restart or resume a loop or a run on a host other than the local harness. The reaper SHALL NOT return a run parked `handed_to_lane` to `waiting`. When the local harness host is itself over its ceiling, the watch SHALL hand nothing off and SHALL send at most one notice per product per hour naming the readings and the command a person may run to start the remote loop, without running it.

#### Scenario: a handed run is not reaped back {#coding-loop/FR-846/S1}
- **GIVEN** a run parked `handed_to_lane` whose server process is gone
- **WHEN** the reaper runs
- **THEN** the run stays `handed_to_lane` and no turn starts on its server

#### Scenario: a slow local harness gets a notice, not a remote start {#coding-loop/FR-846/S2}
- **GIVEN** `hand_to_lane` naming `l1`, `l1` over its ceiling at three readings, and a recording stub for every `ssh` and loop start command
- **WHEN** the watch ticks twice within an hour
- **THEN** no loop or run start command is recorded for any host, and one notice names `l1`'s readings and the start command

### Requirement: `coding-loop/FR-847` - hand-offs and host load are visible

Each hand-off SHALL be a run event `run_handed_to_lane` with server, local host, lane name, reason, the readings that decided it and its cost in seconds split into push, lane start and first-turn start. `mix lagrange.loop status --hosts` SHALL print per harness host of the fleet its projected load per core, ceiling, running turns, lanes and free disk, read as the hand-off rule reads them.

#### Scenario: a hand-off is recorded with its cost {#coding-loop/FR-847/S1}
- **GIVEN** the hand-off of `coding-loop/FR-844/S1`
- **WHEN** the run's events are read
- **THEN** one `run_handed_to_lane` event names `s1`, `l1`, the lane, the reason and three cost figures that sum to the hand-off's wall time within 1 s

#### Scenario: status prints every harness host {#coding-loop/FR-847/S2}
- **GIVEN** stub readings of two harness hosts
- **WHEN** `mix lagrange.loop status --hosts` runs
- **THEN** it prints one line per host with its load per core, ceiling, running turns, lanes and free disk
