## ADDED Requirements

### Requirement: `coding-loop/FR-736` - a decided ask never outlives the ask it answered

At each tick the watch SHALL read every open, decided ask item against
its run. When the run went back to `waiting` after the item was
decided, by a resume and a new park, the watch SHALL revise the item to the run's new ask,
clear its decision and log `asked again after the answer`. When the
run is `running` and neither the delivery's owner nor a loop unit of
the run is alive, the watch SHALL record `delivery_failed` with the
reason `its run was left running by delivery OWNER`, so the three-tries
rule of `coding-loop/FR-462` applies; after the last try the run SHALL
end `failed` as a crashed run does, its item SHALL close under
`coding-loop/FR-737`, and the picker takes the task again. After the
first case, `decide` SHALL take a new answer to the run.

#### Scenario: a run that asked again takes a new answer {#coding-loop/FR-736/S1}
- **GIVEN** an ask item decided at 10:00 whose run went `running` and came back `waiting` at 10:05 with another ask
- **WHEN** the watch ticks, and the owner decides the run again
- **THEN** the item reads the new ask with no decision, and the second decision is recorded, not refused as `already decided`

#### Scenario: a run left running by a dead delivery {#coding-loop/FR-736/S2}
- **GIVEN** a decided ask whose delivery unit is gone and whose run reads `running` with no loop unit alive
- **WHEN** the watch ticks three times
- **THEN** three `delivery_failed` events are recorded, the run reads `failed`, and the item is closed with `its run is failed`

#### Scenario: a live delivery is left alone {#coding-loop/FR-736/S3}
- **GIVEN** a decided ask whose run reads `running` while its delivery unit is alive
- **WHEN** the watch ticks
- **THEN** nothing is recorded and the item keeps its decision

### Requirement: `coding-loop/FR-737` - an ask item of a run that cannot take an answer is closed

`decide ITEM` SHALL find an open item by its id whatever its target.
At each tick the watch SHALL close every open ask item whose run is
`failed` (a withdrawn run included), `converged`, `stalled` or
`refused`, or is gone, with the reason `its run is STATE`, or `its run
was withdrawn: REASON` for a withdrawn run. `decide` on such an item SHALL close it with
the same reason and print it, instead of refusing it as not waiting.

#### Scenario: an ask item of a failed run {#coding-loop/FR-737/S1}
- **GIVEN** an open ask item whose target is `ask:RUN` and whose run is `failed`
- **WHEN** `decide ITEM-PREFIX yes` runs before any tick
- **THEN** the item is found, closed with `its run is failed`, and the command prints that reason and exits 0

#### Scenario: the tick closes items of ended runs {#coding-loop/FR-737/S2}
- **GIVEN** open ask items of a withdrawn run, a converged run, a run deleted from the store and a waiting run
- **WHEN** the watch ticks
- **THEN** the first three are closed, the first with `its run was withdrawn: <reason>`, the second with `its run is converged`, the third with `its run is gone` and the waiting run's item stays open

### Requirement: `coding-loop/FR-740` - an answer to a blocked run withdraws it with no coder turn

When a decided ask's text is one of the picker's skip reasons or a
person-red ask (`coding-loop/FR-524`), its delivery SHALL withdraw the
run with the reason `blocked: <ask's first line>; the picker takes the
task again`, close the item and start no coder turn and no gate. The
picker SHALL take the task again by its own rules once the block
clears. Any other ask SHALL be delivered as now.

#### Scenario: a run waiting for another change to land {#coding-loop/FR-740/S1}
- **GIVEN** a waiting run whose ask is the picker's skip reason `waits for 101 to land`, decided `ok`
- **WHEN** the watch delivers it
- **THEN** the run is withdrawn with the blocked reason, the item closes, and no coder turn or `mix precommit` is started

#### Scenario: a question about the work is delivered {#coding-loop/FR-740/S2}
- **GIVEN** a waiting run whose ask is a design question the coder wrote, decided `use option B`
- **WHEN** the watch delivers it
- **THEN** the coder resumes with the answer as now
