## ADDED Requirements

### Requirement: `coding-loop/FR-838` - a run may execute on a remote agent host

When `loop: [executor:]` names a fleet host whose row has `agents:` holding the product, and that host's agent admission (`deployment/FR-586`) admits, the runner SHALL create the run's worktree on that host as the agent account from the host's fetch cache of the product's loop mirror with `pushurl` set to the loop mirror (`deployment/FR-557`), seed its build from that host's warm slot of the same lock key when one exists, start every coder and reviewer turn there as a transient unit in `lagrange-agents.slice` through one multiplexed SSH connection per run, read the turn's stream on the loop host, and push each task commit and each turn-end keep ref `refs/loop/<run>/<task>` to the loop mirror before the next turn starts. When the host refuses, the turn SHALL run on the loop host as before and the run's log SHALL name the refusal.

#### Scenario: a turn runs remotely and its ref reaches the loop mirror {#coding-loop/FR-838/S1}
- **GIVEN** a loop checkout with `loop: [executor: "h2"]`, a fleet whose row `h2` has `agents:` holding the product, a recording `ssh` that runs its command in a scratch directory standing for `h2`, and a scratch bare repository as the loop mirror
- **WHEN** the runner runs one coder turn that commits a task
- **THEN** the turn's command was given to the recording `ssh` with the run's control path, no `lagrange-as` call was made on the loop host, and the mirror holds the task commit and `refs/loop/<run>/<task>` before the next turn starts

#### Scenario: a refusal runs the turn here and says why {#coding-loop/FR-838/S2}
- **GIVEN** the setup of S1 with the host's admission answering "1 free gate seat, 2 reserved"
- **WHEN** the runner starts the turn
- **THEN** the turn runs through `lagrange-as` on the loop host and the run log holds `executor h2 refused: 1 free gate seat, 2 reserved`

### Requirement: `coding-loop/FR-839` - a lost link ends the turn, not the run

A remote turn unit SHALL stop itself when its controller connection has been gone for 300 s. The runner SHALL record a turn whose remote stream ended without a result as `harness_fault` with cause `link`, return the run to `waiting`, and start its next turn from the last ref it pushed. Every push from a remote worktree SHALL use `--force-with-lease` with the ref's sha the runner last recorded.

#### Scenario: the link drops mid turn {#coding-loop/FR-839/S1}
- **GIVEN** the setup of `coding-loop/FR-838/S1` with the recording `ssh` exiting 255 after the turn's first stream line
- **WHEN** the runner handles the turn's end
- **THEN** the turn event has outcome `harness_fault` and cause `link`, the run is `waiting`, and its next worktree starts at the last pushed `refs/loop/<run>/<task>`

#### Scenario: a stale remote cannot overwrite a restarted run {#coding-loop/FR-839/S2}
- **GIVEN** a run whose `refs/loop/<run>/<task>` moved on the mirror after the runner restarted it, and the old remote worktree still alive
- **WHEN** the old worktree pushes its ref with the lease of its last recorded sha
- **THEN** the mirror refuses the push and the ref keeps the restarted run's sha

### Requirement: `coding-loop/FR-840` - a run says where it executes

Each run row, turn event and `gate_run` event SHALL carry `executor_host`: the fleet name of the host the turn or gate ran on, `local` for the loop host. `mix lagrange.loop status` SHALL print it per running run. The turn limit of `coding-loop/FR-321` SHALL count a remote host's turns against that host's own limit, read from its host profile, and not against the loop host's.

#### Scenario: status names the executor {#coding-loop/FR-840/S1}
- **GIVEN** two running runs, one on the loop host and one on `h2`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** their rows read `local` and `h2`, and the turn event of the `h2` run carries `executor_host: "h2"`

#### Scenario: each host keeps its own turn limit {#coding-loop/FR-840/S2}
- **GIVEN** a loop host limit of 2 with 2 local run units, and `h2` with a limit of 4 and 1 remote turn
- **WHEN** the watch ticks with a waiting run whose executor is `h2`
- **THEN** the run starts on `h2`, and a waiting run with no executor does not start
