## ADDED Requirements

### Requirement: `coding-loop/FR-844` - a run moves only at a turn boundary and carries its work through its keep ref

A move SHALL happen only after a turn has ended and before the next starts. It SHALL write the worktree's uncommitted changes to `refs/loop/<run>/<task>` as a park does, push the ref to the canonical mirror with `--force-with-lease`, create the run's worktree on the target from the target's fetch cache and its warm slot of the run's lock key (else a cold build), pass the target's readiness check, start the next turn on the target as a new session with the run's handoff prompt, and only then free the source worktree. A move SHALL NOT copy `_build`, `deps` or agent session files between hosts. When any step before the target's first turn fails, the run SHALL continue on the source.

#### Scenario: uncommitted work arrives on the target {#coding-loop/FR-844/S1}
- **GIVEN** a run on host `h1` whose worktree holds an uncommitted edit after a turn, a target `h2` with a warm slot of the run's lock key, and recording `ssh` scripts standing for both hosts
- **WHEN** the runner moves the run to `h2`
- **THEN** the canonical mirror's `refs/loop/<run>/<task>` holds the edit, the `h2` worktree's tree equals that ref's tree, no command copied `_build`, `deps` or `~/.claude` between the scratch hosts, and the `h1` worktree is freed after the `h2` turn started

#### Scenario: a failed target keeps the run on the source {#coding-loop/FR-844/S2}
- **GIVEN** the setup of S1 with the target's readiness check failing on its disk floor
- **WHEN** the runner moves the run
- **THEN** the next turn starts on `h1` in the same worktree and the run log names the target's refusal

### Requirement: `coding-loop/FR-845` - balancing moves a run only when the gain is clear and lasting

When `loop: [moves: true]` is set, the watch SHALL ask for a move of a running run only when its host's projected load per core was over the host's ceiling at three readings spanning at least 10 min, another host passing every placement filter (`coding-loop/FR-843`) is lower by at least 0.5 per core, the run has been on its host for at least 30 min, it has not moved in the last 60 min, and the product's measured move cost (the median of its last 5 moves, else 480 s) is under a quarter of the run's expected remaining turn time (its median turn time times its remaining tasks).

#### Scenario: a lasting overload with a clear gain moves {#coding-loop/FR-845/S1}
- **GIVEN** a run on `h1` for 40 min with no earlier move, `h1` over its ceiling at readings 0, 5 and 10 min, `h2` lower by 1.2 per core, a move cost of 300 s and 3 remaining tasks at a median turn of 900 s
- **WHEN** the watch ticks
- **THEN** it asks for a move to `h2`

#### Scenario: a short spike, a recent move or a high cost does not move {#coding-loop/FR-845/S2}
- **GIVEN** the setup of S1 changed one way at a time: `h1` over its ceiling at two readings only; a move 45 min ago; a move cost of 900 s
- **WHEN** the watch ticks in each case
- **THEN** it asks for no move, and the run log names the rule that held it

### Requirement: `coding-loop/FR-846` - the workstation takes only attended runs

A fleet row with role `:workstation` SHALL be a placement target only for a run started attended from a session on that workstation, while the session's controller connection is alive. A lost connection SHALL be the link fault of `coding-loop/FR-839`, and the run's next turn SHALL be placed on another host.

#### Scenario: an unattended run never goes to the workstation {#coding-loop/FR-846/S1}
- **GIVEN** a workstation `mac` at load 0.1 per core and a loop host at 2.0 per core, and an unattended run
- **WHEN** the watch places the run
- **THEN** placement drops `mac` as "workstation: attended runs only"

#### Scenario: a sleeping workstation sends the run back {#coding-loop/FR-846/S2}
- **GIVEN** an attended run on `mac` whose controller connection ends after a turn's first stream line
- **WHEN** the runner handles the turn's end and the watch ticks
- **THEN** the turn is `harness_fault` with cause `link`, and the next turn is placed on a server host

### Requirement: `coding-loop/FR-847` - moves and host load are visible

Each move SHALL be a run event `run_moved` with source, target, reason, the readings that decided it and its cost in seconds split into push, fetch, ready and first-turn start. `mix lagrange.loop status --hosts` SHALL print per fleet host its projected load per core, ceiling, running turns, free gate seats and free disk, read as placement reads them.

#### Scenario: a move is recorded with its cost {#coding-loop/FR-847/S1}
- **GIVEN** the move of `coding-loop/FR-844/S1`
- **WHEN** the run's events are read
- **THEN** one `run_moved` event names `h1`, `h2`, the reason and four cost figures that sum to the move's wall time within 1 s

#### Scenario: status prints every host {#coding-loop/FR-847/S2}
- **GIVEN** stub readings of two hosts
- **WHEN** `mix lagrange.loop status --hosts` runs
- **THEN** it prints one line per host with its load per core, ceiling, running turns, free gate seats and free disk
