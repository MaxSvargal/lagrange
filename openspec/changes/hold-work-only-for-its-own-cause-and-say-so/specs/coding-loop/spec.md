## MODIFIED Requirements

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) task runs of a stream that converged or parked for their own cause (`coding-loop/FR-442`), the loop SHALL hold when the median tokens per converged task exceeds `cost_ceiling`, or the share of own parks exceeds `park_ceiling` (default 0.3); a park on a dependency, a person or a machine and a task skipped by `coding-loop/FR-235` or `coding-loop/FR-443` SHALL take no place in the window. A change with no `stream:` SHALL be a stream of its own, and `cost_ceiling` SHALL have no default; unset, only the share of own parks is read. A share breach where one change owns more than half of the window's own parks SHALL place the hold `breaker:<change>` on that change alone, and any other breach SHALL place `stream:<name>`; the hold (`coding-loop/FR-011`) SHALL name the number and its ceiling, and the watch SHALL start nothing it holds. The hold SHALL expire after `breaker_hold` (default 6 hours), and `resume --stream NAME` or `resume --change NAME` SHALL lift it earlier; after an expiry the first own park of the held stream or change SHALL place the hold again for twice the last expiry, at most 48 hours, and its first converged run SHALL reset the expiry to `breaker_hold`. A lift by command SHALL start the window afresh, and the placing and the lift SHALL be seen as `coding-loop/FR-445` states.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** a stream of changes A, B and C whose last ten task runs hold four own parks, two of A, one of B and one of C
- **WHEN** the watch reads the base
- **THEN** the hold `stream:<name>` is placed naming 0.4 and 0.3

#### Scenario: no ceiling {#coding-loop/FR-031/S3}
- **GIVEN** no `cost_ceiling` and a change with no `stream:` whose last ten converged tasks used 900000 tokens each
- **WHEN** the watch reads the base
- **THEN** nothing is held

#### Scenario: parks on a machine and a dependency are not counted {#coding-loop/FR-031/S4}
- **GIVEN** a stream whose last 14 ended task runs are 8 converged runs, 4 parks with cause `machine` and 2 parks with cause `dependency`
- **WHEN** the watch reads the base
- **THEN** nothing is held, because the window holds 8 runs, fewer than `cost_window`

#### Scenario: one change at fault is held alone {#coding-loop/FR-031/S5}
- **GIVEN** a stream of changes A and B whose last ten task runs hold four own parks, all of A
- **WHEN** the watch reads the base
- **THEN** the hold `breaker:A` is placed, no hold `stream:<name>` is placed, and B still starts

#### Scenario: an expired hold is half open {#coding-loop/FR-031/S6}
- **GIVEN** a hold `stream:core` placed with `breaker_hold: 6h` and a clock moved 6 hours and 1 minute on
- **WHEN** the watch ticks, the stream's next task run parks for its own cause, and the watch ticks again
- **THEN** the first tick lifts the hold and starts the stream, and the second places `stream:core` again expiring 12 hours after it was placed

## ADDED Requirements

### Requirement: `coding-loop/FR-441` - the watch archives a landed change that has no open task

On the first tick that reads an approved change on the base whose `tasks.md` has tasks and no open task, that is not archived, and that no live loop, claim or hold covers, the watch SHALL start one archive run: in a fresh worktree of the base it SHALL archive the change as a converged loop does, run the product's commit gate, and land the commit through the landing queue as a plan commit lands (`coding-loop/FR-032`). The item `coding-loop/FR-421` keeps for the change SHALL name the archive run while it runs and SHALL close once the change is archived on the base. A failed archive or a red gate SHALL leave the base unchanged, add the first finding to that item, and start no second archive run of the change until the base commit changes.

#### Scenario: a landed change is archived and its dependents start {#coding-loop/FR-441/S1}
- **GIVEN** approved change 09 on the base with three ticked tasks and no open task, and approved changes 10 and 11 that depend on 09
- **WHEN** the watch ticks, the archive run lands, and the watch ticks again
- **THEN** the base holds `09: archive` with 09 under the archive, the item for 09 is closed, and the second tick starts 10 and 11

#### Scenario: the item names the run {#coding-loop/FR-441/S2}
- **GIVEN** the change 09 of S1 and an archive run started by the first tick
- **WHEN** `inbox` runs before the run lands
- **THEN** the one item for 09 names the archive run's id and `holds 2`

#### Scenario: a failing archive is reported once {#coding-loop/FR-441/S3}
- **GIVEN** change 09 of S1 whose `openspec archive` exits 1 with a finding
- **WHEN** the watch ticks three times on the same base commit
- **THEN** exactly one archive run starts, the base is unchanged, and the item for 09 names the finding

#### Scenario: a claimed change is left to its holder {#coding-loop/FR-441/S4}
- **GIVEN** change 09 of S1 claimed by a local branch
- **WHEN** the watch ticks
- **THEN** no archive run starts

### Requirement: `coding-loop/FR-442` - a park records whether its cause is the task's own

The closing note's schema SHALL take `blocked_on`, one of `task`, `dependency`, `person` and `machine` (default `task`), with `blocked_ref` naming the change, the task or the resource. The loop SHALL record a park's cause on its `verdict` event as `cause` and SHALL keep the agent's claim only when the base confirms it: `dependency` when `blocked_ref` names a change under `openspec/changes/` that is not archived or an open task of the same change, `person` when the park's ask is addressed to the person, and `machine` when `blocked_ref` names a resource of `loop: [resources:]` that the host profile does not list. Any other park, an unconfirmed claim, a refusal, a stall and a harness fault SHALL be recorded with cause `task` and SHALL count as the task's own; an unconfirmed claim SHALL also keep `claimed` with the agent's value.

#### Scenario: a confirmed machine cause {#coding-loop/FR-442/S1}
- **GIVEN** `loop: [resources: [onec_stand: "a 1C stand"]]`, a host profile with no resources, and a task whose closing note sets `blocked_on: machine` and `blocked_ref: onec_stand`
- **WHEN** the run parks
- **THEN** its `verdict` event holds `cause: machine` and `blocked_ref: onec_stand`

#### Scenario: an unconfirmed cause counts as the task's own {#coding-loop/FR-442/S2}
- **GIVEN** the setting of S1 and a closing note with `blocked_on: machine` and `blocked_ref: gpu`
- **WHEN** the run parks
- **THEN** its event holds `cause: task` and `claimed: machine`

#### Scenario: a dependency that already landed {#coding-loop/FR-442/S3}
- **GIVEN** a closing note with `blocked_on: dependency` naming change X, once with X under `openspec/changes/` and once with X archived
- **WHEN** each run parks
- **THEN** the first event holds `cause: dependency` and the second `cause: task`

#### Scenario: a note with no cause {#coding-loop/FR-442/S4}
- **GIVEN** a closing note with `blocked` text and no `blocked_on`
- **WHEN** the run parks
- **THEN** its event holds `cause: task`

### Requirement: `coding-loop/FR-443` - a task marked `{needs: RESOURCE}` waits for a host that has it

The task picker SHALL start no run for an open task marked `{needs: R}` (one name, or several separated by commas) unless the host profile's `resources:` lists every name, and SHALL treat it as `coding-loop/FR-235` treats an attended task: a `skipped` event with the reason `needs R`, one line in `status`, and a change that ends `waiting`, is not finished or landed, and holds its dependents. A name that `loop: [resources:]` does not declare SHALL NOT make the task wait, so a park of it counts as the task's own (`coding-loop/FR-442`), and `mix gatehouse.openspec.check` fails on that marker, naming the task and the name. The watch SHALL keep one inbox item per missing resource for the person, `waiting on resource R: K tasks of N changes`, revised in place and closed when no open task waits on R. A waiting run of a task the picker now skips for `needs` SHALL be withdrawn as `coding-loop/FR-248` withdraws.

#### Scenario: a task that needs an absent stand is skipped {#coding-loop/FR-443/S1}
- **GIVEN** `loop: [resources: [onec_stand: "a 1C stand"]]`, a host profile with no resources, and open tasks 9.1 `{needs: onec_stand}` and 9.2 plain
- **WHEN** the loop runs the change
- **THEN** only 9.2 gets a run, a `skipped` event names 9.1 with `needs onec_stand`, no event of 9.1 has kind `verdict` or `harness_fault`, and the loop ends `waiting`

#### Scenario: one item per resource {#coding-loop/FR-443/S2}
- **GIVEN** the setting of S1 and three changes holding five tasks marked `{needs: onec_stand}`
- **WHEN** the watch ticks twice and `inbox` runs
- **THEN** it lists one person item reading `waiting on resource onec_stand: 5 tasks of 3 changes` and no item per task

#### Scenario: a host that has the resource runs the task {#coding-loop/FR-443/S3}
- **GIVEN** the change of S1 and a host profile with `resources: [onec_stand]`
- **WHEN** the loop runs the change
- **THEN** 9.1 gets a run and the resource's item closes once no task waits on it

#### Scenario: an undeclared resource does not hold the task {#coding-loop/FR-443/S4}
- **GIVEN** no `loop: [resources:]` and an open task marked `{needs: printer}` whose run parks with `blocked_on: machine` and `blocked_ref: printer`
- **WHEN** the loop runs the change
- **THEN** the task gets a run, no `skipped` event names it, and the park's event holds `cause: task` and `claimed: machine`

#### Scenario: an undeclared resource is a lint error {#coding-loop/FR-443/S5}
- **GIVEN** `loop: [resources: [onec_stand: "a 1C stand"]]` and a change whose task 2.1 is marked `{needs: printer}`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with one finding naming the change, task 2.1 and `printer`, and a task marked `{needs: onec_stand}` gives none

### Requirement: `coding-loop/FR-444` - every hold carries a lift condition, and the watch lifts it

`pause`, `pause --unprioritized` and `pause --staging` SHALL take one of `--for DURATION` (`30m`, `2h`, `1d`), `--until TIME` (ISO 8601), `--until-load N` (the 5-minute load average, read as `coding-loop/FR-431` reads it, at or below N) and `--until-resumed`, and SHALL refuse, exit 2 and place nothing, a hold `--by orchestrator` with none of the first three. A person's hold with no flag SHALL hold until resumed. Each tick, before it decides the starts, the watch SHALL lift every active hold whose condition holds, with `lifted_by: watch`, one `hold_lifted` event naming the condition and the value read, and one line in `log`. A load the watch cannot read SHALL leave a load condition unmet. A command lift (`resume ...`) SHALL lift a hold whatever its condition.

#### Scenario: the 2026-11-14 hold lifts when the load falls {#coding-loop/FR-444/S1}
- **GIVEN** `pause --unprioritized --by orchestrator --until-load 40` placed at a 5-minute load of 133, and approved change A with no priority
- **WHEN** the watch ticks at a load of 52, then at a load of 7
- **THEN** the first tick keeps the hold and A waits, and the second lifts it with an event naming `load 7.0 at or below 40` and starts A

#### Scenario: a hold for a time {#coding-loop/FR-444/S2}
- **GIVEN** `pause --by orchestrator --for 2h --reason "converge"` and a clock moved 1 hour 59 minutes on, then 2 hours 1 minute on
- **WHEN** the watch ticks at each
- **THEN** the hold stands at the first tick and is lifted by the watch at the second

#### Scenario: an orchestrator hold with no condition is refused {#coding-loop/FR-444/S3}
- **GIVEN** no hold
- **WHEN** `pause --unprioritized --by orchestrator --reason load` runs, then the same with `--until-resumed`
- **THEN** both exit 2 naming `--for`, `--until` and `--until-load`, and no hold is placed

#### Scenario: an unreadable load keeps the hold {#coding-loop/FR-444/S4}
- **GIVEN** the hold of S1 and a load reader that fails
- **WHEN** the watch ticks
- **THEN** the hold stands

### Requirement: `coding-loop/FR-445` - placing or lifting a hold is seen in the inbox and the verdict stream

Placing any hold except an account's limit hold (`coding-loop/FR-013`) SHALL open one inbox item of kind `hold`, keyed by the hold, for the person when the person placed it and for the orchestrator otherwise, whose question reads `hold TARGET by BY, AGE: REASON; lifts CONDITION; holds N changes` and whose recommended answer is the command that lifts it. Placing any hold SHALL append one `hold` row, and lifting it one `hold_lifted` row, to the host verdict stream in the row shape of `coding-loop/FR-362`, naming the repository, the target, who placed or lifted it, the reason and the condition. Lifting a hold SHALL close its item. `status` SHALL list each active hold with the same age, condition and count of held changes.

#### Scenario: a breaker hold is told {#coding-loop/FR-445/S1}
- **GIVEN** a stream whose window breaches `park_ceiling`
- **WHEN** the watch places `stream:core` and `inbox` runs
- **THEN** the stream file holds one `hold` row naming `stream:core`, `loop` and the expiry, and the inbox lists one orchestrator item for the hold with its age, `lifts at <time>` and the count of held changes

#### Scenario: a lift closes the item and is streamed {#coding-loop/FR-445/S2}
- **GIVEN** the hold of `coding-loop/FR-444/S1` and its item
- **WHEN** the watch lifts it
- **THEN** the item is closed and the stream holds one `hold_lifted` row naming `watch` and the condition

#### Scenario: a person's hold is the person's item {#coding-loop/FR-445/S3}
- **GIVEN** no hold
- **WHEN** `pause --reason "release day"` runs and `inbox` runs
- **THEN** the inbox lists one person item for the hold reading `lifts when resumed`

#### Scenario: a usage limit hold opens no item {#coding-loop/FR-445/S4}
- **GIVEN** a turn refused by a usage limit with a reset in 20 minutes
- **WHEN** the loop holds the account and `inbox` runs
- **THEN** the inbox has no `hold` item and the stream holds one `hold` row for `limit:<account>`
