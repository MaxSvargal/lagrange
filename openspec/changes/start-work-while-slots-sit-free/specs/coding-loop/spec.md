## ADDED Requirements

### Requirement: `coding-loop/FR-10010` - the watch keeps its wait items and crash alerts with one read per tick

The watch SHALL keep its `wait:`, `crashed:` and `orphaned:` items each with one read of the open items, the missing ones opened in one insert, a changed reason revised, and every other item under the prefix closed in one update. The number of reads SHALL NOT grow with the number of waiting changes.

#### Scenario: an unchanged tick reads once {#coding-loop/FR-10010/S1}
- **GIVEN** 10, then 1000 changes waiting with unchanged reasons
- **WHEN** the watch records its waits
- **THEN** each record costs one store query

#### Scenario: a tick opens, revises and closes in batches {#coding-loop/FR-10010/S2}
- **GIVEN** five open wait items and a tick whose waits keep one, change the reason of another and add a new one
- **WHEN** the watch records its waits
- **THEN** exactly the three wanted items are open with the wanted reasons, and the crash alerts of 200 changes cost the queries of one

### Requirement: `coding-loop/FR-2259` - a same-ask hold on a usage-limit refusal lifts at its window

A same-ask hold (`coding-loop/FR-286`) whose ask is a usage-limit refusal naming `until TIME` SHALL record TIME as its `until`. Each watch tick SHALL lift such a hold once TIME has passed, TIME read from the hold's reason when it has no `until`, with `lifted_by: window`, a `lifted` event naming the hold and TIME, and a log line. The runs are retried once; only a refusal naming a later window SHALL hold the change again. A same-ask hold on any other ask SHALL stay until resumed.

#### Scenario: the window passes {#coding-loop/FR-2259/S1}
- **GIVEN** three runs of change C parked on `limit refused: ... until 2026-12-10T13:00Z`
- **WHEN** the watch ticks at 12:59:59, then at 13:00:00
- **THEN** the hold stands at the first, is lifted at the second with a `lifted` event, and the same runs place no new hold

#### Scenario: an older hold and a later window {#coding-loop/FR-2259/S2}
- **GIVEN** a same-ask hold placed with no `until` whose reason names the window, or runs refused again naming a later window
- **WHEN** the watch ticks past the window
- **THEN** the older hold lifts, and the later refusal holds the change until its own window

### Requirement: `coding-loop/FR-2260` - a crash breaker retries once on new code

Past the crash limit (`coding-loop/FR-326`), when the newest loop of a change ended in a platform crash recorded under another code identity than the watch runs, or under none, the watch SHALL start the change once more from its branch and close the crash item. A platform crash on the code the watch runs SHALL keep the breaker and its item.

#### Scenario: new code retries, a crash on it keeps the breaker {#coding-loop/FR-2260/S1}
- **GIVEN** three platform crashes of change C under code A
- **WHEN** the watch ticks under A, then under B, and the started loop crashes under B
- **THEN** nothing starts under A, C starts once under B, and the next tick under B starts nothing and keeps one crash item

### Requirement: `coding-loop/FR-2261` - gc ends a loop row whose runner is gone and that holds no lease

`mix lagrange.loop gc` SHALL end `failed` each loop of the repository with no outcome whose owner is not alive and that holds no lease, recording an `orphaned` event with the owner and `by: gc` and reaping its open runs, and SHALL print `closed: loop ID`. A loop that holds a lease or whose owner lives SHALL stay.

#### Scenario: a dead loop row ends, a leased one stays {#coding-loop/FR-2261/S1}
- **GIVEN** a loop whose owner process is gone and holds no lease, one whose owner is gone but holds a lease, and one whose owner lives
- **WHEN** gc runs
- **THEN** the first ends `failed` with an `orphaned` event by gc, and the other two keep no outcome

### Requirement: `coding-loop/FR-2262` - the steward closes run_ended and orphaned items by rule

When a policy entry of a repository takes `item` rows, the steward pass SHALL read the open `run_ended` and `orphaned` items of the loop repositories the repository's ask rows name, each as a row with `row: item`, its `kind`, `key`, `change` and `loop`. The close rules `run_ended` and `orphaned` SHALL close an item once its change has landed (`coding-loop/FR-1879`) or a code loop of its change started after the item's loop; `run_ended` SHALL also close an item an open `orphaned` item of its change carries, and SHALL leave an item whose loop has a run waiting on an ask. On the host the close SHALL close the item with its reason.

#### Scenario: a run_ended item {#coding-loop/FR-2262/S1}
- **GIVEN** a `run_ended` item of loop L of change C
- **WHEN** the rule reads it with no later loop, then after a later loop of C started, or with an `orphaned` item of C open and no run of L waiting
- **THEN** it stays at first and closes after, naming the later loop or the orphaned item

#### Scenario: an orphaned item {#coding-loop/FR-2262/S2}
- **GIVEN** an `orphaned` item of loop L of change C
- **WHEN** a later loop of C starts
- **THEN** the rule closes it

#### Scenario: a pass closes the item {#coding-loop/FR-2262/S3}
- **GIVEN** a close entry with `trigger: [row: "item", kind: "run_ended"]` and `rule: "run_ended"`, past its shadow pass
- **WHEN** the steward passes over a `run_ended` item a later loop carries
- **THEN** the close is sent for the item, and the host closes it with the reason
