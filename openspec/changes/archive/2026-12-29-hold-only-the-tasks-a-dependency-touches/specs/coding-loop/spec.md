## ADDED Requirements

### Requirement: `coding-loop/FR-2104` - a change starts on the tasks its unmet dependencies do not hold

The watch SHALL start an approved, planned change that has an unmet dependency when at least one of its open tasks is free of every unmet dependency (`verification/FR-9123`), and SHALL keep it waiting on its dependencies when none is. The loop's task picker SHALL skip each task an unmet dependency outside the loop's own changes holds, with the reason `held by its dependency D, which R`, and SHALL run the free tasks in their usual order.

#### Scenario: the watch starts a change with a free task and its loop skips the held one {#coding-loop/FR-2104/S1}
- **GIVEN** approved change b with an open task on `lib/b/ledger.ex`, and c depending on b with task 1.1 on `lib/c/form.ex` and task 1.2 on `lib/b/ledger.ex`
- **WHEN** the watch ticks and c's tasks are picked
- **THEN** b and c start, 1.1 is picked and 1.2 is skipped as held by its dependency b, which has not landed

#### Scenario: a dependency in the loop's own line holds no task {#coding-loop/FR-2104/S2}
- **GIVEN** the changes of S1 run in one loop
- **WHEN** c's tasks are picked
- **THEN** 1.1 and 1.2 are both picked

#### Scenario: a change whose every task is held waits {#coding-loop/FR-2104/S3}
- **GIVEN** b of S1, and c depending on b whose only task names no path
- **WHEN** the watch ticks
- **THEN** b starts and c waits on b
