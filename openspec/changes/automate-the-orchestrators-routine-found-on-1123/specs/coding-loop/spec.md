## ADDED Requirements

### Requirement: `coding-loop/FR-764` - a routed gate's compile runs on the check host while the loop host is over its floor

When `Lagrange.Loop.Gate.Route` sends a `precommit` or a `prepush` to a remote seat (`coding-loop/FR-723`, `coding-loop/FR-729`) and the loop host's one-minute load per core is above its route floor (host profile `route_floor`, default the profile's `load_per_core`), the check SHALL NOT run Mix in the run's worktree. It SHALL commit the worktree's tree outside every branch, bundle that commit over the newest base the seat's mirror holds, and pipe the bundle to the seat's lane gate as `Gatehouse.GateSlot.Offload` does, with a client that boots no Mix project, so the dependency fetch, the compile and the gate all run on the seat. The route line SHALL say `compile on SEAT (local load L per core over the floor F)`. A seat that refuses or does not answer SHALL be handled as `coding-loop/FR-723` and `coding-loop/FR-1503` handle a refusal; a run that then falls back to the loop host compiles there as today. At or under the floor the check SHALL route as before, except on a loop host whose `mix` is the `lagrange-mix` shim (`coding-loop/FR-1919`): there the remote command's executable resolves, through the PATH and its links, to a file named `lagrange-mix`, which would send `mix gatehouse.remote` itself to a seat where `GATEHOUSE_LOCAL_ONLY=1` leaves it no seat. A gate run on such a host SHALL NOT start that nested `mix gatehouse.remote`; it SHALL take the bundle route at any load and any route floor, `0` among them, and the route line SHALL say `compile on SEAT (this host's mix is lagrange-mix)`. A remote run whose output holds `gatehouse.remote: no remote seat NAME` is the harness's fault, never the seat's verdict, even after a seat line: the check SHALL run the gate here, as for a refusal of its own host (`coding-loop/FR-824`), with `route: harness: gatehouse.remote found no remote seat NAME; running here` in its log and `route` `place: local, seat: null` with that reason. `route_floor: 0` SHALL keep today's route.

#### Scenario: an overloaded loop host sends the whole gate {#coding-loop/FR-764/S1}
- **GIVEN** a loop host at load 88 on 16 cores, a route floor of 1.5, a remote seat `check-178` the route picks, and a `mix` executable stub that records each call
- **WHEN** the run's check runs `precommit`
- **THEN** the stub recorded no call in the worktree, the seat received one bundle of the worktree's tree, and the route line names `compile on check-178`

#### Scenario: a light loop host routes as before {#coding-loop/FR-764/S2}
- **GIVEN** the seat of S1 and a loop host at load 8 on 16 cores
- **WHEN** the run's check runs `precommit`
- **THEN** `mix gatehouse.remote precommit --seat check-178` ran in the worktree, as in `coding-loop/FR-723/S1`

#### Scenario: a compile error on the seat is a red, not a refusal {#coding-loop/FR-764/S3}
- **GIVEN** the hosts of S1 and a tree with a compile error
- **WHEN** the run's check runs `precommit`
- **THEN** the check is red with a `compile` finding and `seat: check-178`, and the log holds no `refused the run` line

#### Scenario: a gate run on a shim host never starts a nested `mix gatehouse.remote` {#coding-loop/FR-764/S4}
- **GIVEN** the seat of S1, a loop host at load 8 on 16 cores, and a remote command `mix` that is a link to a recording stub named `lagrange-mix`
- **WHEN** the run's check runs `prepush` with `route: true`
- **THEN** the stub recorded no call, the seat received one bundle of the worktree's tree, the check is the seat's green run, and the route line names `compile on check-178 (this host's mix is lagrange-mix)`

#### Scenario: a seat output with no remote seat runs the gate here {#coding-loop/FR-764/S5}
- **GIVEN** the seat of S1, a loop host at load 8 on 16 cores, and a remote command that prints the seat's line, then `gatehouse.remote: no remote seat check-178`, and exits 2
- **WHEN** the run's check runs `prepush` with `route: true`
- **THEN** the gate ran here, the check is the local run's verdict, the log holds `route: harness: gatehouse.remote found no remote seat check-178; running here`, and the check's `route` is `place: local, seat: null` with that reason

### Requirement: `coding-loop/FR-765` - a base conflict starts a resolver session before it becomes an ask

When the merge of `coding-loop/FR-253` conflicts, the runner SHALL run the agent resolution of `coding-loop/FR-470` with no `standing: [base_moved: :merge]` setting, under every other condition FR-470 sets (the reserved paths, the reserved radius, one attempt per base commit and change, the gate on the merged tree). The resolution SHALL run as a coder session of its own, started with the conflicted paths, the base commit and the instruction to merge the base and resolve those paths, and SHALL count against the turn limit. Only when that session fails, as FR-470 defines a failure, SHALL the runner open the ask of FR-253, followed by the session's id and its first finding. `loop: [resolve_base: false]` SHALL keep today's ask.

#### Scenario: a conflict is resolved with no setting {#coding-loop/FR-765/S1}
- **GIVEN** no `standing:` setting, a base commit that changes `lib/a.ex` which the loop branch changes too, and a scripted coder session that resolves it and commits the merge
- **WHEN** the runner starts the next task
- **THEN** a session of its own ran with `lib/a.ex` in its prompt, a `base_merged` event records `resolved_by: agent`, no ask opens, and the task's turn starts on the merged branch

#### Scenario: a failed session opens the ask {#coding-loop/FR-765/S2}
- **GIVEN** the conflict of S1 and a scripted session that leaves a conflict marker
- **WHEN** the runner starts the next task
- **THEN** HEAD is the head before the merge and one orchestrator ask opens that names `lib/a.ex`, the session's id and the marker

#### Scenario: the setting turns it off {#coding-loop/FR-765/S3}
- **GIVEN** the conflict of S1 and `loop: [resolve_base: false]`
- **WHEN** the runner starts the next task
- **THEN** no session runs and the ask of `coding-loop/FR-253` opens

### Requirement: `coding-loop/FR-766` - a wait the loop can clear itself never becomes an ask

The runner SHALL NOT open an `ask` or `raised` item for a task whose only block is one of these, and SHALL instead place a hold named for its cause that `status` lists under `Waiting:` (`coding-loop/FR-421`):

- `after:TASK`: an earlier task of the same change, under `coding-loop/FR-465`, whose commit is not on the run's branch, whether it has not converged or converged on another branch. The hold SHALL lift when the branch holds that task's commit, after the runner brings it in as `coding-loop/FR-253` brings a base.
- `gate:SEAT`: the task's gate waits behind another run for a heavy seat or a lane-gate seat, or its wait ran out (`environment: heavy_run`). The hold SHALL lift when the seat's report shows a free seat, and the gate SHALL run again on the same tree.

A coder's ask whose text the dependency match of `coding-loop/FR-528` reads as such a block SHALL be withdrawn into the hold, with its items closed. A task SHALL leave the hold and run with no answer from anyone. A hold that lasts longer than `wait_alarm` (default 4 hours) SHALL be one notice, not an ask.

#### Scenario: an earlier task converged on another branch {#coding-loop/FR-766/S1}
- **GIVEN** a change whose task 2.1 converged on branch `loop/c/r1`, and a run `r2` of the change whose task 2.2 needs it and whose branch lacks its commit
- **WHEN** the runner picks 2.2 in `r2`
- **THEN** no ask opens, `status` lists `after:2.1` for 2.2, and once `loop/c/r1` lands on the base the hold lifts and 2.2 starts with no answer

#### Scenario: a gate queued behind another run {#coding-loop/FR-766/S2}
- **GIVEN** a task whose gate check ends `environment: heavy_run` with a seat report of 0 free seats
- **WHEN** the runner reads the check
- **THEN** no ask opens, `status` lists `gate:check-178`, and when the report shows a free seat the gate runs again on the same tree

#### Scenario: a coder's dependency ask is withdrawn into the hold {#coding-loop/FR-766/S3}
- **GIVEN** a coder turn that ends with the ask "task 3.2 needs 3.1, which is not on this branch"
- **WHEN** the runner records the ask
- **THEN** the inbox holds no item for the task and `status` lists `after:3.1`

### Requirement: `coding-loop/FR-767` - the watch frees disk below a watermark before it starts a run

Before it starts a run, the watch SHALL read the free share of the file system that holds the loop's worktrees. When it is under `disk_floor` (`loop:` setting, a share of the file system, default 0.10; 0 turns it off), the watch SHALL run `gc` (`coding-loop/FR-026`, `coding-loop/FR-352`) and remove the `_build` and `deps` of every warm slot and worktree no live or parked run uses, before it starts the run. It SHALL record a `disk_gc` event with the free share before and after and the bytes freed, and print one line in `status`. When the share is still under the floor, the run SHALL wait under the hold `disk` and the watch SHALL put one notice in the inbox naming the share and the largest kept worktrees; it SHALL NOT start the run.

#### Scenario: low disk is freed before a run {#coding-loop/FR-767/S1}
- **GIVEN** a stubbed free share of 0.06, a `disk_floor` of 0.10, and a finished loop's worktree with a `_build` of 400 MB
- **WHEN** the watch is about to start a run
- **THEN** that worktree is gone before the run starts, and a `disk_gc` event records the share before and after and the bytes freed

#### Scenario: a parked run's build is kept {#coding-loop/FR-767/S2}
- **GIVEN** the share of S1 and a parked run's worktree
- **WHEN** the watch runs the clean-up
- **THEN** the parked worktree and its `_build` remain

#### Scenario: still low after gc {#coding-loop/FR-767/S3}
- **GIVEN** a share that stays at 0.06 after the clean-up
- **WHEN** the watch is about to start a run
- **THEN** no run starts, the run waits under the hold `disk`, and the inbox holds one notice with the share

### Requirement: `coding-loop/FR-768` - an orchestrator command runs a brief as an agent on a named account

`mix lagrange.loop delegate BRIEF --account NAME` SHALL run the brief file as an agent session on the account `NAME` of the loop's account pool (`coding-loop/FR-240`), through the delegate row of `deployment/FR-547`, in a `systemd --user` unit of the run slice, with the agent's output written to a log as it streams. The loop SHALL know the session ended by the exit of its process, never by reading the log, so a final line such as "still waiting" does not keep it open. On exit it SHALL put one inbox item for the orchestrator with the brief's name, the account, the exit status, the duration and the session's last message, and SHALL record a `delegate_ended` event. A second delegate of the same brief while one runs SHALL be refused naming the running one. The command SHALL return once the unit started and print its id; `--wait` SHALL block until the exit.

#### Scenario: the end is the exit, not a log line {#coding-loop/FR-768/S1}
- **GIVEN** a stub agent that prints "still waiting" as its last line, writes its log only at exit, and exits 0 after 2 seconds
- **WHEN** `mix lagrange.loop delegate brief.txt --account dev2 --wait` runs
- **THEN** it returns after the exit, and the inbox holds one orchestrator item naming `brief.txt`, `dev2`, exit 0 and the last message

#### Scenario: a failed agent is reported {#coding-loop/FR-768/S2}
- **GIVEN** a stub agent that exits 1
- **WHEN** the delegate runs
- **THEN** the inbox item names exit 1 and a `delegate_ended` event records it

#### Scenario: one delegate per brief at once {#coding-loop/FR-768/S3}
- **GIVEN** a delegate of `brief.txt` still running
- **WHEN** a second `mix lagrange.loop delegate brief.txt --account dev2` runs
- **THEN** it is refused naming the running unit

### Requirement: `coding-loop/FR-769` - the watch steps its turn limit by measured load and records each step

When `turn_step` is on (`loop:` setting, default on), the watch SHALL read, once a minute, the one-minute load per core of the loop host and of every remote seat the route knows (`Gatehouse.HeavyRun.Remote.report/1`). When every reading stayed under the floor (`load_per_core` of `coding-loop/FR-412`) for 5 readings in a row and every slot of the current limit is taken, it SHALL raise the limit of turns at once by one. When any reading is above the floor for 2 readings in a row, it SHALL lower it by one. The limit SHALL stay within `turn_min` (default 1) and `turn_max` (default the limit `deployment/FR-375` sets, else `Lagrange.Loop.Limits.default/1`). A lowered limit SHALL stop no running turn. Each step SHALL be recorded as a `turn_limit_step` event with the old and new limit and every seat's load per core, and `mix lagrange.loop metrics` SHALL list the steps and the time spent at each limit. A limit a steer set (`coding-loop/FR-404`) SHALL be the new value the watch steps from.

#### Scenario: idle seats raise the limit {#coding-loop/FR-769/S1}
- **GIVEN** a limit of 4 with 4 turns running, a loop host at 0.5 per core and a remote seat at 0.2 per core for 5 readings, a floor of 1.5 and a `turn_max` of 8
- **WHEN** the watch ticks
- **THEN** the limit is 5 and a `turn_limit_step` event records 4 to 5 with both loads

#### Scenario: one hot seat lowers it {#coding-loop/FR-769/S2}
- **GIVEN** a limit of 5 and a loop host at 5.5 per core for 2 readings
- **WHEN** the watch ticks
- **THEN** the limit is 4, no running turn stopped, and the event records 5 to 4

#### Scenario: the bounds hold {#coding-loop/FR-769/S3}
- **GIVEN** a limit at `turn_max` with idle seats, and a limit at `turn_min` with a hot seat
- **WHEN** the watch ticks in each case
- **THEN** neither limit changes and no step is recorded

#### Scenario: the steps reach the metrics {#coding-loop/FR-769/S4}
- **GIVEN** the steps of S1 and S2
- **WHEN** `mix lagrange.loop metrics` runs
- **THEN** it lists both steps and the time spent at limits 4 and 5
