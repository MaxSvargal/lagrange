## ADDED Requirements

### Requirement: `coding-loop/FR-2151` - an answer to a stalled run is recorded and queues a restart

`mix lagrange.loop answer RUN TEXT` and `answer --runs` SHALL record the decision for a stalled run that is its change's newest loop, under the item lock, on the open `stalled:CHANGE:LOOP` item when there is one and otherwise on a hold item with target `restart:RUN`, and SHALL print `restart queued` for that run. In a `--runs` list such a run SHALL count as recorded. A stalled run that is not its change's newest loop SHALL be refused with the loop that superseded it.

#### Scenario: a stalled run takes an answer {#coding-loop/FR-2151/S1}
- **GIVEN** a change whose newest loop stalled and whose `stalled:` item is open
- **WHEN** `answer RUN TEXT` runs for that loop's run
- **THEN** the item carries the decision, the command prints `restart queued` and exits 0

#### Scenario: a stalled run in a batch is recorded {#coding-loop/FR-2151/S2}
- **GIVEN** a waiting run A and a stalled run B that is its change's newest loop
- **WHEN** `answer --runs A,B TEXT` runs
- **THEN** both are recorded, B's line says `restart queued`, and the command exits 0

#### Scenario: a superseded stalled run is refused {#coding-loop/FR-2151/S3}
- **GIVEN** a stalled run whose change has a newer loop
- **WHEN** `answer RUN TEXT` runs
- **THEN** it is refused naming the newer loop and nothing is recorded

### Requirement: `coding-loop/FR-2152` - the watch restarts an answered stalled change with the answer first

At its next tick with room, the watch SHALL start the change of a decided `coding-loop/FR-2151` item from the answered loop's branch, under the limits, claims and locks of any start. The coder's first prompt SHALL carry the answer text and the stall's finding. The restart SHALL NOT use a stall retry, and the stalls after it SHALL count from one. The item SHALL close when the loop starts. When the change has a newer loop, is not approved, or its run was withdrawn, the item SHALL close with that reason and nothing SHALL start.

#### Scenario: the answer opens the restarted loop {#coding-loop/FR-2152/S1}
- **GIVEN** a decided item for a stalled run with answer `use the cached fixture`, and room on the host
- **WHEN** the watch ticks
- **THEN** a loop of the change starts from the stalled loop's branch, its first prompt contains `use the cached fixture` and the finding, and the item is closed

#### Scenario: a final stall answered starts a fresh count {#coding-loop/FR-2152/S2}
- **GIVEN** a change stalled 3 times with `stall_retries: 2`, whose final item was answered, and whose restarted loop stalls once more on the same finding
- **WHEN** the watch ticks after a base move
- **THEN** the head counts 1 stall and retries, and no person item opens

#### Scenario: a change withdrawn after the answer starts nothing {#coding-loop/FR-2152/S3}
- **GIVEN** a decided item for a stalled run whose change is no longer approved
- **WHEN** the watch ticks
- **THEN** no loop starts and the item closes naming the change's status
