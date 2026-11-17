## ADDED Requirements

### Requirement: `testing/FR-1318` - a prepush runs its cheap stage before it waits for a seat

A prepush that would wait for a product seat or a host seat SHALL, before it waits, run the steps of its cheap stage (`testing/FR-1309`) whose prerequisites all lie in the stage, holding no seat. A prepush whose seats are free SHALL take them and run its cheap stage inside the seat as `testing/FR-1308` says. When one of them fails, the gate SHALL let the other early cheap steps that started finish and print their findings, SHALL start no further step and take no seat, SHALL list the steps it did not run as `not run: cheap red in <step>`, and SHALL exit 1. `mix prepush --all` and `GATEHOUSE_CHEAP_STOP=0` SHALL run no early stage.

#### Scenario: a cheap red takes no seat {#testing/FR-1318/S1}
- **GIVEN** both host seats held by other runs, a prepush whose cheap stage holds `loop.rehearsal` and `text`, and `text` failing
- **WHEN** the prepush starts
- **THEN** it exits 1 within 60 s, its log holds no `wait` event for a seat, and its summary names `text` as the cheap red

#### Scenario: the findings of the whole early stage print {#testing/FR-1318/S2}
- **GIVEN** the run of S1 with `loop.rehearsal` also failing
- **WHEN** it ends
- **THEN** the findings of both steps print

#### Scenario: a cheap step that needs the build stays for the seat {#testing/FR-1318/S3}
- **GIVEN** a cheap step that needs `compile`
- **WHEN** the early stage runs
- **THEN** that step does not start before the seat is held

#### Scenario: the explicit whole run {#testing/FR-1318/S4}
- **GIVEN** the run of S1 started as `mix prepush --all`, and again with `GATEHOUSE_CHEAP_STOP=0`
- **WHEN** each starts
- **THEN** each waits for its seat first, as without this rule

### Requirement: `testing/FR-1319` - a green early stage waits for the seat and is not run twice

When the early cheap stage of `testing/FR-1318` passes, the prepush SHALL wait for its seats as it does without this rule, and once it holds them SHALL start none of the steps the early stage passed on that tree.

#### Scenario: the seat run skips the passed steps {#testing/FR-1319/S1}
- **GIVEN** an early stage in which `loop.rehearsal` and `text` pass, and a seat that frees after 20 s
- **WHEN** the run holds the seat
- **THEN** it starts neither `loop.rehearsal` nor `text`, and its summary lists them as passed on this tree

#### Scenario: a changed tree reruns them {#testing/FR-1319/S2}
- **GIVEN** the run of S1 where a tracked file the two steps read changes while it waits
- **WHEN** it holds the seat
- **THEN** it reruns the steps whose key changed
