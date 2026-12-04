## ADDED Requirements

### Requirement: `coding-loop/FR-1498` - a red that only load made is rerun unchanged, not stalled

When a gate red has no failure but ExUnit timeouts, no test reported as
failing alone (`testing/FR-1006`), and the host's load per core at the red
was over the loop's `load_per_core`, the runner SHALL NOT stall the task as
`the turn moved no line` and SHALL NOT reuse that red under
`coding-loop/FR-526`. It SHALL record a `load_red` event naming the gate log,
wait until the load per core is under `load_per_core`, and run the same gate
on the same tree once more without a coder turn. Only a second red, or a red
with any other failure, SHALL take today's path. No ask SHALL be raised for
the first such red.

#### Scenario: a timeout-only red under load is rerun {#coding-loop/FR-1498/S1}
- **GIVEN** a precommit red whose only failure is one ExUnit 60 s timeout, 24 tests skipped, taken at load 200 on 16 cores with `load_per_core` 6
- **WHEN** the runner reads the verdict and the load later falls to 40
- **THEN** a `load_red` event is recorded, no ask is raised, and the same gate runs once more on the same tree with no coder turn between

#### Scenario: a red with a test that fails alone stalls as today {#coding-loop/FR-1498/S2}
- **GIVEN** the same red, but one test also reported as failing alone
- **WHEN** the runner reads the verdict
- **THEN** no `load_red` event is recorded and the task takes the path of `coding-loop/FR-526`

#### Scenario: the rerun's red is final {#coding-loop/FR-1498/S3}
- **GIVEN** a `load_red` rerun that ends red again
- **WHEN** the runner reads its verdict
- **THEN** the task stalls or asks as today and no third run starts

### Requirement: `coding-loop/FR-1499` - the running watch serves the loop's read and decide commands without a build

While a loop's watch runs, it SHALL listen on a socket under the loop's state
directory, readable by the loop's group, and SHALL answer `status`, `inbox`,
`log`, `priority`, `answer`, `decide`, `pause`, `resume`, `withdraw` and
`limits` with the same output and exit codes as the Mix command. A client
script installed with the loop SHALL send the command to that socket and
SHALL NOT boot Mix, compile or wait on the checkout's build lock. When no
watch answers within 5 seconds the client SHALL say so on stderr and run
today's Mix command. `loop: [serve: false]` SHALL turn the socket off.

#### Scenario: a priority set while the build lock is held {#coding-loop/FR-1499/S1}
- **GIVEN** a running watch and another process holding the build lock of the loop's checkout
- **WHEN** the client sets the priority of a change
- **THEN** the priority is written and the client exits 0 within 5 seconds, and the lock holder is never waited on

#### Scenario: no watch, the Mix path {#coding-loop/FR-1499/S2}
- **GIVEN** a loop whose watch is stopped
- **WHEN** the client runs `inbox`
- **THEN** stderr names the missing watch and the output equals that of `mix lagrange.loop inbox`

### Requirement: `coding-loop/FR-1500` - the orchestrator's remote client carries its identity and the revision

`lagrange-loop --host NAME COMMAND` SHALL reach the loop of the host named in
the person's hosts file (`coding-loop/FR-404`) over SSH and its served socket,
and SHALL run every command as actor `orchestrator` whatever
`GATEHOUSE_ACTOR` the remote unit's environment sets. For a command that
takes `--rev`, the client SHALL read the current revision itself when none is
given, and on a stale revision SHALL read it again and retry once. Every
reply SHALL begin with the host, the loop's root and its revision, and the
client SHALL exit non-zero when the loop it reached is not the one the hosts
file names. The MCP entry of `coding-loop/FR-405` SHALL use the same client.

#### Scenario: priority from the orchestrator with no revision given {#coding-loop/FR-1500/S1}
- **GIVEN** a remote loop at priority revision 31 whose unit environment sets `GATEHOUSE_ACTOR=runner`
- **WHEN** the client runs `priority CHANGE 5` with no `--rev`
- **THEN** the priority is written by actor `orchestrator` at revision 32, and the reply names the host, the root and revision 32

#### Scenario: a different loop is named, not used {#coding-loop/FR-1500/S2}
- **GIVEN** a hosts entry for root `/home/dev1/loops/_loop` and an MCP or SSH target that reaches a loop at another root with revision 0
- **WHEN** the client runs `status`
- **THEN** it exits non-zero naming both roots and writes nothing

### Requirement: `coding-loop/FR-1501` - every loop command takes one flag vocabulary

Every `mix lagrange.loop` command and the client of `coding-loop/FR-1499`
SHALL accept `--by`, `--reason`, `--json` and `--host`, recording `--reason`
with the command's event where it writes one and ignoring it where it writes
none. `inbox` SHALL accept `--kind KIND` and `--change CHANGE`. An unknown
switch SHALL be refused with a line naming the switches the command accepts.

#### Scenario: a reason on a priority {#coding-loop/FR-1501/S1}
- **GIVEN** a loop
- **WHEN** `priority CHANGE 3 --reason "owner asked"` runs
- **THEN** it exits 0 and the priority event carries the reason

#### Scenario: the inbox filtered {#coding-loop/FR-1501/S2}
- **GIVEN** an inbox of asks, waits and approvals over two changes
- **WHEN** `inbox --kind ask --change C1` runs
- **THEN** only the asks of C1 are printed

#### Scenario: an unknown switch names the accepted ones {#coding-loop/FR-1501/S3}
- **GIVEN** a loop
- **WHEN** `status --verbose` runs
- **THEN** it exits non-zero and the line lists `--by`, `--reason`, `--json` and `--host`

### Requirement: `coding-loop/FR-760` - the watch lands waiting green lanes as one batch

Until `land-green-lanes-in-host-trains` is in effect, when two or more
converged branches or green lanes of one repository wait for a prepush, the
watch SHALL at its next tick run `mix lagrange.land` (`coding-loop/FR-359`)
on them with `--batch`, packing them by the conflict forecast of
`coding-loop/FR-357`, and SHALL NOT start a prepush per branch. A branch the
forecast puts in no batch, or one the batch's bisection returns, SHALL take
today's own prepush. The watch SHALL record each batch with its branches and
verdict.

#### Scenario: three green lanes, one prepush {#coding-loop/FR-760/S1}
- **GIVEN** three converged branches of one repository with disjoint paths, each waiting for a prepush
- **WHEN** the watch ticks
- **THEN** one batch prepush runs for the three, and on green all three land and no per-branch prepush was started

#### Scenario: an overlapping branch goes alone {#coding-loop/FR-760/S2}
- **GIVEN** two waiting branches whose changed paths overlap outside the merge-driver paths
- **WHEN** the watch ticks
- **THEN** they are in different batches, and a batch of one runs its own prepush as today

### Requirement: `coding-loop/FR-761` - a push reports the ref the remote holds

`mix gatehouse.lane.push` and the `push` step of `mix gatehouse.person`
(`coding-loop/FR-472`) SHALL, after the push, read the pushed ref from the
remote and SHALL exit non-zero, with a last line `not pushed: REF is SHA`,
when the push failed or the remote ref differs from the pushed commit. On
success the last line SHALL be `pushed SHA to REF`.

#### Scenario: a refused pre-push hook fails the step {#coding-loop/FR-761/S1}
- **GIVEN** a bare remote and a pre-push hook that refuses the push
- **WHEN** the push step runs and its output is piped into `tail`
- **THEN** the step exits non-zero, the last line reads `not pushed: REF is ...`, and the remote ref is unchanged

#### Scenario: a push that reached the remote {#coding-loop/FR-761/S2}
- **GIVEN** a bare remote that accepts the push
- **WHEN** the push step runs
- **THEN** it exits 0 and the last line names the commit the remote now holds

### Requirement: `coding-loop/FR-762` - a lane's person steps are prepared by its agent and committed in one shown command

An agent that needs a person step (a `contract.yaml` edit, a person commit)
SHALL write it as a prepared step under the lane's `person/` directory: a
patch, the commit message with its `Approved-By: person` trailer, and the
runbook of `coding-loop/FR-472` that applies and commits it. The agent SHALL
NOT apply the patch. `mix gatehouse.person --lane LANE` SHALL print every
prepared step of the lane, each patch's diff and message in order, ask once,
and on yes run the steps as one runbook under the person's own actor; on no
it SHALL change nothing. The command SHALL refuse to run under actor `agent`,
`runner` or `delegate`, as person-gated commands are refused today.

#### Scenario: two prepared steps, one yes {#coding-loop/FR-762/S1}
- **GIVEN** a lane with two prepared steps, a `contract.yaml` patch and a person commit
- **WHEN** the person runs `mix gatehouse.person --lane LANE` and answers yes
- **THEN** both diffs and messages were printed before the question, both commits exist with the `Approved-By: person` trailer, and the summary reads `ok 2/2`

#### Scenario: an agent cannot run it {#coding-loop/FR-762/S2}
- **GIVEN** the same lane
- **WHEN** the command runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it exits non-zero, nothing is applied and nothing is committed

#### Scenario: a no changes nothing {#coding-loop/FR-762/S3}
- **GIVEN** the same lane
- **WHEN** the person answers no
- **THEN** the worktree and the branch are as before

### Requirement: `coding-loop/FR-763` - a hand-back ends the session's background waiters

The lane protocol's hand-back step SHALL stop every background command and
log waiter the session started before it writes the hand-back record, and the
record SHALL list any it could not stop. The hand-back SHALL be the session's
last message.

#### Scenario: a waiter left running is stopped {#coding-loop/FR-763/S1}
- **GIVEN** a lane session with two background log waiters still running
- **WHEN** it hands back
- **THEN** the hand-back record lists no running waiter, and the session emits no message after the hand-back
