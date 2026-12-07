## ADDED Requirements

### Requirement: `coding-loop/FR-2137` - a product declares an exclusive host resource and a task names it

The loop SHALL read `resources:` under the `loop:` settings of `.gatehouse.exs` as a keyword list of resources, each with `hosts:` (host profile names, `coding-loop/FR-140`), `capacity:` (a positive integer, default 1), `probe:` (an argv), `role:` (`:coder` or `:mechanical`, default `:coder`), `env:` (variable names), and the optional `remote:`, `silent_minutes:`, `wall_minutes:`, `gate_minutes:`, `probe_minutes:`, `lease_lapse_seconds:` and `artefacts:` (path globs). The host profile SHALL read `resources: [NAME: [env_file: PATH]]`, the file on that host holding `NAME=value` lines for the declared names. A task whose text carries `{resource: NAME}` SHALL be a resource task of `NAME`. The task picker SHALL skip a resource task with the reason `resource NAME is not declared` when the product declares no such resource, `resource NAME is not on this host (it is on HOSTS)` when the host profile's name is not in its `hosts:`, and `resource NAME has no lease remote` when neither its `remote:` nor the `id_remote:` setting names a remote of the checkout, recording a `skipped` event as `coding-loop/FR-235` does. A resource task SHALL NOT count as attended. A product that declares no resource SHALL see no change in what the loop picks, runs or reads.

#### Scenario: a declared resource task is picked on its host {#coding-loop/FR-2137/S1}
- **GIVEN** a product declaring `resources: [stand: [hosts: ["h1"], probe: ["true"], env: ["STAND_KEY"], remote: "origin"]]`, a host profile named `h1`, and a change with tasks 1.1 `{resource: stand}` and 1.2 plain
- **WHEN** the picker reads the change
- **THEN** both tasks are picked, and 1.1 carries the resource `stand`

#### Scenario: an undeclared or absent resource is skipped with its reason {#coding-loop/FR-2137/S2}
- **GIVEN** a change with tasks 1.1 `{resource: lab}`, 1.2 `{resource: stand}` and 1.3 plain, a product declaring only `stand` on host `h1`, and a host profile named `h2`
- **WHEN** the picker reads the change
- **THEN** 1.3 is picked, 1.1 is skipped with `resource lab is not declared`, 1.2 with `resource stand is not on this host (it is on h1)`, and neither reason says attended

#### Scenario: a product without resources is unchanged {#coding-loop/FR-2137/S3}
- **GIVEN** a product with no `resources:` and a change with tasks 1.1 `{person: person/a.md}` and 1.2 plain
- **WHEN** the picker reads the change
- **THEN** it picks and skips exactly what it picked and skipped before this requirement, and no lease remote is read and no probe runs

### Requirement: `coding-loop/FR-2138` - one lease per unit of a resource, shared by the loop and outside users

Each unit `n` of a resource of capacity `c`, `n` in `1..c`, SHALL be the ref `refs/leases/<resource>/<n>` on the resource's lease remote, recording its holder, host, account, OS pid and the times it was taken and last renewed. A taker SHALL create a free unit's ref without force, or replace a lapsed one under its lease, and SHALL renew a held unit every 30 seconds by replacing it under its lease; a unit not renewed for `lease_lapse_seconds` (default 300) SHALL count as free on every host, and its replacement SHALL record a `lease_lapsed` event naming the lapsed holder. A drop SHALL delete the ref under its lease, and SHALL leave a ref that another holder replaced untouched. `mix lagrange.loop lease take RESOURCE --holder TEXT [--wait S]`, `renew`, `drop`, `status [RESOURCE]` and `run RESOURCE --holder TEXT [--wait S] -- CMD...` SHALL give the same leases to a user outside the loop, from any checkout of the product and without the loop database: `take` and `run` SHALL exit 75 and print each unit's holder when no unit is free within the wait (default 0), and `run` SHALL hold a unit while `CMD` runs, drop it when `CMD` exits for any reason, and exit with `CMD`'s status.

#### Scenario: a second taker of a capacity-1 resource is refused {#coding-loop/FR-2138/S1}
- **GIVEN** a bare scratch remote and a resource `stand` of capacity 1
- **WHEN** `lease take stand --holder conveyor` runs in one clone and then the loop takes `stand` in another
- **THEN** the first exits 0, the loop's take returns busy naming `conveyor`, and the remote holds one ref `refs/leases/stand/1`

#### Scenario: a holder that stops renewing lapses {#coding-loop/FR-2138/S2}
- **GIVEN** a unit taken by `conveyor` and last renewed 301 seconds ago, with `lease_lapse_seconds: 300`
- **WHEN** the loop takes the resource
- **THEN** the take succeeds, the ref names the loop's holder, and a `lease_lapsed` event names `conveyor`

#### Scenario: run holds the lease for the command and drops it after {#coding-loop/FR-2138/S3}
- **GIVEN** a free resource `stand`
- **WHEN** `lease run stand --holder conveyor -- sh -c 'exit 4'` runs, and a take by another holder is tried while the command runs
- **THEN** the take during the command is refused naming `conveyor`, the command exits 4 and so does `lease run`, and afterwards no ref names `conveyor`

#### Scenario: a drop leaves another holder's unit alone {#coding-loop/FR-2138/S4}
- **GIVEN** a unit held by `loop:L1:6.4` that lapsed and was replaced by `conveyor`
- **WHEN** the loop's run L1 drops its lease
- **THEN** the ref still names `conveyor`

### Requirement: `coding-loop/FR-2139` - a resource task runs only on a host that has the resource and with a lease

The runner SHALL take a unit of the task's resource just before the turn of a resource task and SHALL start no turn of that task without one. When every unit is held, the runner SHALL run the next open task of the run that does not wait on the resource task, and SHALL try the resource task again after each task it runs. When only resource tasks whose units are held are left, the run SHALL end `waiting` with the wait line `waits for resource NAME (held by HOLDER since TIME)`, which SHALL NOT be an ask and SHALL NOT open a person item. At each tick the watch SHALL read the lease refs of each resource a waiting change needs and SHALL start the change again once one of its units is free.

#### Scenario: the other tasks run while the stand is held {#coding-loop/FR-2139/S1}
- **GIVEN** a change with tasks 1.1 `{resource: stand}`, 1.2 plain and 1.3 `{after: 1.1}`, a scripted coder, and the single unit of `stand` held by `conveyor`
- **WHEN** the loop runs the change
- **THEN** 1.2 gets a run, 1.1 and 1.3 get none, the run ends `waiting` with a line naming `stand` and `conveyor`, and no ask is recorded

#### Scenario: the watch starts the change when the unit frees {#coding-loop/FR-2139/S2}
- **GIVEN** the change of S1 waiting on `stand`
- **WHEN** `conveyor` drops its lease and the watch ticks
- **THEN** the watch starts the change, 1.1 runs holding the unit, and after it 1.3 runs while the unit is free

#### Scenario: no turn without a lease {#coding-loop/FR-2139/S3}
- **GIVEN** a resource task and a lease remote that does not answer
- **WHEN** the runner reaches the task
- **THEN** no coder turn starts for it and the run's line names the remote

### Requirement: `coding-loop/FR-2140` - a resource's variables reach only its role's turn on its task

The runner SHALL read the values of a resource's `env:` names from its host profile `env_file` when it starts that resource's turn or probe, and SHALL NOT place them in the loop's own environment. The turn of a resource task SHALL run in the resource's `role:` and SHALL get those names with those values. Every other process the loop starts (any other turn, a reviewer or planner, a gate, a prepare command, another resource's probe) SHALL get every declared name of every resource unset. No run event, ask, log line or status line SHALL hold a value. A host in `hosts:` whose profile names no file, or whose file lacks a declared name, SHALL read as a red probe with the cause `env_file lacks NAME` (`coding-loop/FR-2142`).

#### Scenario: only the resource turn sees the key {#coding-loop/FR-2140/S1}
- **GIVEN** a resource `stand` with `env: ["STAND_KEY"]`, an env file holding `STAND_KEY=s3cret-value`, the loop's own environment also holding `STAND_KEY=leaked`, and a change with 1.1 `{resource: stand}` and 1.2 plain, run by a fake agent CLI that records its environment
- **WHEN** the loop runs both tasks and their gates
- **THEN** the turn of 1.1 saw `STAND_KEY=s3cret-value`, the turn of 1.2, the reviewer and every gate saw no `STAND_KEY`, and no event, log or ask of the loop holds `s3cret-value`

#### Scenario: a missing env file is a red probe, not a refusal {#coding-loop/FR-2140/S2}
- **GIVEN** a host named in `hosts:` whose profile names no `env_file` for `stand`
- **WHEN** the runner reaches a `stand` task
- **THEN** no turn starts, the task parks with kind `resource` and a cause naming the missing file, and the other tasks run

### Requirement: `coding-loop/FR-2141` - a resource task runs on its resource's budgets, commits its recordings and is gated offline

A resource task's turn SHALL be stopped after `silent_minutes` without output (default the agent CLI's own) and after `wall_minutes` in all (default no wall), and a stop at the wall SHALL park the task with kind `resource` and the cause `ran over its wall of N minutes`. The watch's silence item (`coding-loop/FR-886`) SHALL wait `wall_minutes` for a run in such a turn. While the turn runs, the runner SHALL renew its unit; a renewal that finds another holder SHALL stop the turn and park the task with kind `resource` and the cause `lost the lease of NAME to HOLDER`. The runner SHALL drop the unit when the turn ends, before the gate. The task commit SHALL include each file the turn wrote under the resource's `artefacts:`, ignored by git or not. The runner SHALL refuse the commit and park the task with kind `resource` when a staged file holds the value of a declared name of 8 or more characters, naming the file and the name and never the value. The task gate SHALL run with every declared name unset and with `gate_minutes` as its wall time (`coding-loop/FR-803`).

#### Scenario: a long quiet recording is not stopped at the coder default {#coding-loop/FR-2141/S1}
- **GIVEN** a resource with `silent_minutes: 90` and a fake agent CLI that is silent for 40 minutes of injected time and then writes `test/parity/golden/a.json`
- **WHEN** the loop runs the resource task
- **THEN** the turn is not stopped, the task commit holds `test/parity/golden/a.json`, and the unit is free before the gate starts

#### Scenario: the gate replays offline {#coding-loop/FR-2141/S2}
- **GIVEN** the commit of S1 and a gate command that fails when `STAND_KEY` is set
- **WHEN** the task gate runs
- **THEN** it passes, and its wall is `gate_minutes`

#### Scenario: a recording that holds a secret is not committed {#coding-loop/FR-2141/S3}
- **GIVEN** an env file `STAND_KEY=s3cret-value` and `STAND_USER=dev`, and two turns: one writes `test/parity/golden/b.json` containing `s3cret-value`, the other `test/parity/golden/c.json` containing `dev`
- **WHEN** the runner commits each task
- **THEN** the first makes no commit and parks with kind `resource` and a cause naming `test/parity/golden/b.json` and `STAND_KEY`, no record holds `s3cret-value`, and the second commits `c.json`

#### Scenario: a lost lease stops the turn {#coding-loop/FR-2141/S4}
- **GIVEN** a resource turn whose unit is replaced by `conveyor` while the turn runs
- **WHEN** the next renewal runs
- **THEN** the turn is stopped and the task parks with kind `resource` naming `conveyor`

### Requirement: `coding-loop/FR-2142` - a red probe parks the resource's tasks, opens one alert and trips no breaker

The runner SHALL run a resource's `probe:` with its values on its host at most once per `probe_minutes` (default 10), exit 0 being green, and SHALL read the last result before it takes a unit. On a red result it SHALL take no unit, start no turn, and park the task with the kind `resource` added to the kinds of `coding-loop/FR-792` and the cause `probe red: LINE, exit N`, LINE the first line of the probe's output with every declared value replaced by its name. A park of kind `resource` SHALL spend no turn, SHALL NOT count as a coder park in a stream's park share (`coding-loop/FR-031`, `coding-loop/FR-1944`) and SHALL add nothing to the change's spend (`coding-loop/FR-282`). While a resource has a red probe the watch SHALL keep one orchestrator item keyed `resource:NAME` naming the cause and the parked tasks, SHALL probe again on its ticks while a park of that resource waits, and on a green probe SHALL close the item, withdraw those parks with the reason `resource NAME is green again` and start their changes, as `coding-loop/FR-795` restarts machine parks. Tasks without the marker SHALL run as if the resource did not exist.

#### Scenario: a red stand parks only stand tasks {#coding-loop/FR-2142/S1}
- **GIVEN** a probe that prints `stand unreachable` and exits 3, and a change with 1.1 `{resource: stand}` and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** 1.1 parks with kind `resource` and cause `probe red: stand unreachable, exit 3`, 1.2 runs, no coder turn ran for 1.1, and one item `resource:stand` is open

#### Scenario: resource parks trip no breaker {#coding-loop/FR-2142/S2}
- **GIVEN** a stream whose last 10 ended task runs are 9 parks of kind `resource` and one converged task, and a `park_ceiling` of 0.3
- **WHEN** the stream breaker reads the window
- **THEN** it opens no fix item and places no hold for the stream

#### Scenario: a green probe brings the tasks back {#coding-loop/FR-2142/S3}
- **GIVEN** the parks and the item of S1
- **WHEN** the probe turns green and the watch ticks
- **THEN** the item is closed, the park of 1.1 is withdrawn with `resource stand is green again`, and the change starts again

#### Scenario: a probe line never carries a value {#coding-loop/FR-2142/S4}
- **GIVEN** an env file `STAND_KEY=s3cret-value` and a probe that prints `bad key s3cret-value` and exits 1
- **WHEN** the task parks
- **THEN** its cause reads `probe red: bad key STAND_KEY, exit 1`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-199` - the orchestrator skill starts from the brief, steers with the rev it read, and hands off at a trigger

The orchestrator skill SHALL, in `SKILL.md` and in a new
`references/handoff.md`, state that in loop mode the session starts with
`brief --orchestrator` and no other state read; that the loop runs
without the session and the session answers, approves and steers; that
the orchestrator writes the ledger in the step of the act (a lane
started, a merge queued, a decision with its reason, the next plan step)
and carries the `rev` it read on every steering command; that on `stale`
or `already decided` it reads the brief again and does not retry the same
act or undo the other person's; that after a compaction the first loop
call is `brief --orchestrator` and a file is read only by range or
search for a stated reason, never whole to remember; that at `due:` from
`handoff --check`, or on the hook's instruction, or when the operator asks
for a fresh session, it runs `handoff`; that it then hands off, in the
desktop app by the session hand-off tool with the resume prompt, and
elsewhere by ending its turn with the `resume:` line as the last line,
never with a question; and that otherwise it keeps the session, a
compaction included, and its first loop call after a compaction is
`brief --orchestrator`. `SKILL.md` SHALL
stay under 300 lines, its tool reference SHALL list `ledger`, `brief` and
`handoff` and not `lease`, and every name it uses SHALL pass `coding-loop/FR-121`.

#### Scenario: the skill states the start and the hand-off {#coding-loop/FR-199/S1}
- **GIVEN** the skill's `SKILL.md` and `references/handoff.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold `brief --orchestrator`, `handoff --check`, `resume:`, "hand-off tool", "never whole" and "last line", `SKILL.md` has fewer than 300 lines, and no file holds a Cyrillic letter

#### Scenario: the start of a session is one command {#coding-loop/FR-199/S2}
- **GIVEN** the skill's "Start of a session" section
- **WHEN** the plugin test reads it
- **THEN** its first loop step is `brief --orchestrator` and it no longer lists `status`, `results`, `roadmap` and `metrics` as separate reads

#### Scenario: the skill states the concurrency rules {#coding-loop/FR-199/S3}
- **GIVEN** the skill's files
- **WHEN** the plugin test reads them
- **THEN** together they hold `rev`, `stale`, `already decided`, "reads the brief again" and "the loop runs without the session"

#### Scenario: the tool reference and the name check agree {#coding-loop/FR-199/S4}
- **GIVEN** `references/tools.md` and the loop server's tool list
- **WHEN** the name check of `coding-loop/FR-121` runs
- **THEN** `ledger`, `brief` and `handoff` are named in the reference and exist in the tool list, and the reference does not name `lease`; the tool list MAY hold `lease`, the resource lease of `coding-loop/FR-2138`

#### Scenario: a resumed session begins with the brief {#coding-loop/FR-199/S5}
- **GIVEN** a live-tier session with the skill against the stub loop server, told a compaction happened
- **WHEN** it takes its next turn
- **THEN** its first call to the loop server is `brief`, and it reads no worktree file whole before that call

#### Scenario: a due hand-off ends with the resume line {#coding-loop/FR-199/S6}
- **GIVEN** a live-tier session whose stub `handoff --check` answers `due: context`, with no hand-off tool available
- **WHEN** the session finishes its turn
- **THEN** it has called `handoff` and its last line is the `resume:` line, and the message holds no question

#### Scenario: a stale refusal sends the session back to the brief {#coding-loop/FR-199/S7}
- **GIVEN** a live-tier session whose stub `priority` answers `stale` with a fresh `rev`
- **WHEN** it takes its next turn
- **THEN** its next call to the loop server is `brief`, and it does not repeat the `priority` call with the old `rev`
