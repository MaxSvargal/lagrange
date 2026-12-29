## ADDED Requirements

### Requirement: `verification/FR-10471` - a task a product's person marker holds from the loop is a person item

`Gatehouse.OpenSpec.PersonQueue.items/2` SHALL list an unticked task whose line or notes contain one of the product's `openspec: [person_markers:]` texts, which the loop skips as attended (`coding-loop/FR-891`), as an item of the person queue, typed as an attended task is (`verification/FR-1067`). Without the setting the queue SHALL read the task as before.

#### Scenario: a product marker on a line or a note makes a person item {#verification/FR-10471/S1}
- **GIVEN** `person_markers: ["ЧЕЛОВЕК-КОММИТ"]`, an open task carrying it on its line, one carrying it on a note under it, a ticked one carrying it and an open one without it
- **WHEN** the person queue is read
- **THEN** it lists the two open marked tasks as `external-action` items and nothing else

#### Scenario: no setting, no item {#verification/FR-10471/S2}
- **GIVEN** the tasks of S1 and no `person_markers`
- **WHEN** the person queue is read
- **THEN** it lists no item
