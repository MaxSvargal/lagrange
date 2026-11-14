## ADDED Requirements

### Requirement: `coding-loop/FR-427` - a `hold:` in a change's metadata keeps the loop off it

While the base the watch reads sets `hold: REASON` in a change's `.openspec.yaml`, the watch SHALL claim nothing, start no code loop and no plan run for that change, and `status` SHALL list it as held with the reason, `file at SHA8`, its `hold_by` and that a commit removing `hold:` lifts it. A running loop of a held change SHALL start no further agent turn: before each turn it starts, the runner SHALL read the change's active holds, and on finding one it SHALL finish the loop `stopped` (`coding-loop/FR-397`) with the hold's reason, keeping its worktree, its commits and its claim. Once the base no longer sets `hold:`, the next tick SHALL treat the change as it would without the key. `mix lagrange.loop run CHANGE` run by a person SHALL start a held change and print the hold it passes over, and run with `--by orchestrator` SHALL be refused naming the hold.

#### Scenario: a held change does not start {#coding-loop/FR-427/S1}
- **GIVEN** approved, startable change C whose `.openspec.yaml` on the base sets `hold: waiting for the owner's review`
- **WHEN** the watch ticks twice
- **THEN** no claim on C is taken, no loop starts for C, and `status` lists C as held with the reason, `file at <base sha8>`, `hold_by person` and the commit that lifts it

#### Scenario: a running loop stops at its next turn {#coding-loop/FR-427/S2}
- **GIVEN** a loop running task 1.1 of C, and then a commit on the base that sets `hold:` in C's `.openspec.yaml`
- **WHEN** the watch ticks and the runner reaches the end of the running turn
- **THEN** no new turn starts, the loop finishes `stopped` with the hold's reason, its branch and worktree are unchanged, and the claim on C stays

#### Scenario: a commit lifts the hold {#coding-loop/FR-427/S3}
- **GIVEN** C held as in S1
- **WHEN** a commit removing `hold:` lands on the base and the watch ticks
- **THEN** the watch claims and starts C, and `status` lists no hold on C

#### Scenario: a person's run passes over the hold {#coding-loop/FR-427/S4}
- **GIVEN** C held as in S1
- **WHEN** a person runs `mix lagrange.loop run C`, and then the orchestrator runs `mix lagrange.loop run C --by orchestrator`
- **THEN** the first starts a loop and prints the hold it passes over, and the second exits 1 naming the hold and starts nothing

### Requirement: `coding-loop/FR-428` - a file hold and a database hold stand side by side

A change SHALL be held while any hold on it stands, from its file (`coding-loop/FR-427`) or from the loop's database (`coding-loop/FR-396`), and lifting one SHALL NOT lift the other. `status` SHALL list each hold on its own line with its source, `file at SHA8` with its `hold_by`, or `database` with its `--by` and the time it was placed, and with what lifts it. `mix lagrange.loop resume --change C` SHALL lift only database holds and, while a file hold remains, SHALL print that C stays held by its file and what lifts it.

#### Scenario: both holds, lifted one at a time {#coding-loop/FR-428/S1}
- **GIVEN** C with `hold:` on the base and a database hold `change:C` placed by the orchestrator
- **WHEN** `status` runs, then `resume --change C` and the watch ticks, then a commit removes `hold:` and the watch ticks
- **THEN** `status` first lists two holds with their sources; after `resume` it prints that C stays held by its file and C does not start; after the commit C starts

#### Scenario: a database hold alone {#coding-loop/FR-428/S2}
- **GIVEN** C with no `hold:` and a database hold `change:C`
- **WHEN** `status` runs
- **THEN** it lists one hold on C with the source `database`, its `--by`, its time and `resume --change C`

### Requirement: `coding-loop/FR-429` - `hold` and `unhold` write the key, and the person lifts the person's hold

`mix lagrange.loop hold CHANGE --reason TEXT [--by orchestrator]` SHALL set `hold: TEXT` and `hold_by:` (`person`, or `orchestrator` with `--by orchestrator`) in the change's `.openspec.yaml`, and `mix lagrange.loop unhold CHANGE [--by orchestrator]` SHALL remove both keys, each in one commit that changes nothing else, with the trailer `Hold-Set-By:` or `Hold-Lifted-By:`, landed as `priority` lands (`coding-loop/FR-055`). `unhold --by orchestrator` SHALL be refused for a hold whose `hold_by` is `person` or absent, naming the person as the one who lifts it, and SHALL lift a hold whose `hold_by` is `orchestrator`. Both commands SHALL be refused under `GATEHOUSE_ACTOR` `agent` or `runner`, and a refused command SHALL leave the base and the working tree as they were.

#### Scenario: the orchestrator holds and lifts its own hold {#coding-loop/FR-429/S1}
- **GIVEN** approved change C with no hold
- **WHEN** `hold C --reason "worked in a lane" --by orchestrator` runs, then `unhold C --by orchestrator`
- **THEN** the first commit changes only C's `.openspec.yaml`, adding `hold: worked in a lane` and `hold_by: orchestrator` with `Hold-Set-By: orchestrator`, and the second removes both with `Hold-Lifted-By: orchestrator`

#### Scenario: the orchestrator cannot lift the person's hold {#coding-loop/FR-429/S2}
- **GIVEN** C whose `.openspec.yaml` sets `hold: owner review` and no `hold_by`
- **WHEN** `unhold C --by orchestrator` runs
- **THEN** it exits 1 naming the person, makes no commit, and the file is unchanged; `unhold C` run by the person then removes the key

#### Scenario: an agent is refused {#coding-loop/FR-429/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** `hold C --reason x` runs
- **THEN** it exits 1 naming the actor and makes no commit

### Requirement: `coding-loop/FR-430` - a task marked `{hold: REASON}` or `{skip: REASON}` is not run

The task picker SHALL start no run for an open task marked `{hold: REASON}` nor for any open task after it in `tasks.md` order, and SHALL start no run for an open task marked `{skip: REASON}` while it goes on to the tasks after it, as `coding-loop/FR-235` does for an attended task. It SHALL record one `skipped` event naming the marker and the reason for each task it passes over, `status` SHALL list each once, and a change with such a task SHALL end `waiting`, SHALL NOT be finished or landed, and SHALL hold its dependents. A task SHALL count as marked when its line carries the marker in the `tasks.md` of the base the watch last read or of the run's own tree, so a marker removed only on a loop branch still holds.

#### Scenario: a hold is a barrier {#coding-loop/FR-430/S1}
- **GIVEN** open tasks 1.1, 1.2 `{hold: review the schema first}` and 1.3
- **WHEN** the loop runs the change
- **THEN** only 1.1 gets a run, skipped events name 1.2 with its reason and 1.3 as behind the hold of 1.2, and the loop ends `waiting`

#### Scenario: a skip is a gap {#coding-loop/FR-430/S2}
- **GIVEN** open tasks 1.1, 1.2 `{skip: needs the vendor's key}` and 1.3
- **WHEN** the loop runs the change
- **THEN** 1.1 and 1.3 get runs, a skipped event names 1.2 with its reason, and the loop ends `waiting` without a finish gate

#### Scenario: a marker removed on the loop branch {#coding-loop/FR-430/S3}
- **GIVEN** task 1.2 marked `{hold: x}` on the base and a loop branch whose `tasks.md` drops the marker
- **WHEN** the picker runs in that loop
- **THEN** 1.2 gets no run and the skipped event names the base's marker
