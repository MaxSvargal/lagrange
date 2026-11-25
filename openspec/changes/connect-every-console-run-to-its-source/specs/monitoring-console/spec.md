## ADDED Requirements

### Requirement: `monitoring-console/FR-021` - Overview shows the last deploy per target

The Overview SHALL show, per deploy target, the last `deploy.run` with its outcome or `running`, its release and its age. With no deploy reported in 30 days it SHALL say that no deploy was reported and that deploys come from `mix host.deploy`.

#### Scenario: the last deploy per target {#monitoring-console/FR-021/S1}
- **GIVEN** target `staging` deployed `ok` yesterday and now `running`, and target `prod` deployed `failed` an hour ago
- **WHEN** an operator opens the Overview
- **THEN** Deploys shows `staging` running and `prod` failed an hour ago

#### Scenario: no deploy reported {#monitoring-console/FR-021/S2}
- **GIVEN** no `deploy.run` subject
- **WHEN** an operator opens the Overview
- **THEN** Deploys says no deploy was reported and names `mix host.deploy`, and shows no `not collected` mark

### Requirement: `monitoring-console/FR-022` - the land queue shows the landing entry's steps and recent outcomes

Each repository's land queue SHALL show, for the entry being landed, the steps it has passed with each step's time, from its subject's changes, and SHALL show the outcomes of the entries closed in the last 24 hours, newest first, each with its branch, outcome and, for a failed or waiting one, its step and finding. An empty column SHALL say what it waits for.

#### Scenario: steps of the landing entry {#monitoring-console/FR-022/S1}
- **GIVEN** an entry being landed whose subject changed from step `rebase` to `compile` to `proof`
- **WHEN** an operator opens the Overview
- **THEN** its queue lists `rebase` and `compile` with their times and `proof` as the current step

#### Scenario: recent outcomes {#monitoring-console/FR-022/S2}
- **GIVEN** one entry closed `landed` and one closed `waiting` at step `proof` in the last 24 hours
- **WHEN** an operator opens the Overview
- **THEN** Recent shows the landed one and the waiting one with its step and finding

### Requirement: `monitoring-console/FR-023` - Metrics names each figure's writer and counts its records in the range

The Metrics catalog SHALL list every metric name, event kind and state kind a console page reads, each with the module that writes it, and SHALL count a state figure by its changes in the range. A figure with no writer SHALL say so; one with a writer and no record in the range SHALL say none arrived.

#### Scenario: a state figure counts its changes {#monitoring-console/FR-023/S1}
- **GIVEN** a `gate.run` subject that changed three times in the last day
- **WHEN** an operator opens Metrics with range 1d
- **THEN** the Gate runs row reads 3 records and names the gate runner as its writer

#### Scenario: every kind a page reads is listed {#monitoring-console/FR-023/S2}
- **GIVEN** the kinds the Overview, Machines, Waiting, Changes, Gates, Spend and Delivery pages read
- **WHEN** the catalog is built
- **THEN** each kind has a row, `lane.run` and `task_landed` among them
