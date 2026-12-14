## ADDED Requirements

### Requirement: `coding-loop/FR-953` - queueing a branch supersedes the entries it already carries

When the lander queues an entry, it SHALL supersede in the same call every queued or held entry of the same repository whose head is an ancestor of the new entry's head, recording for each the new entry and the reason `descendant`. Before it forms a train, it SHALL drop every queued entry whose head is an ancestor of the base's `main`, recording the reason `merged`. An entry whose head is no ancestor SHALL be left as it is.

#### Scenario: a newer lane head supersedes its ancestor {#coding-loop/FR-953/S1}
- **GIVEN** a queued entry for `lane/a` at commit A and a branch `lane/a2` whose head descends from A
- **WHEN** `lane/a2` is queued
- **THEN** the entry for `lane/a` is superseded with the reason `descendant` naming the `lane/a2` entry, and one entry remains

#### Scenario: a merged entry never forms a train {#coding-loop/FR-953/S2}
- **GIVEN** a queued entry whose head an express landing has already brought to `main`
- **WHEN** the lander forms its next train
- **THEN** the entry is dropped with the reason `merged` and the train does not hold it

#### Scenario: a sibling is kept {#coding-loop/FR-953/S3}
- **GIVEN** two queued entries of one change whose heads are not ancestors of each other
- **WHEN** a third entry descending from only the first is queued
- **THEN** only the first is superseded

### Requirement: `coding-loop/FR-954` - a hold whose cause is a ref lifts when the cause lands

A hold SHALL record its cause as a branch, a commit or a change, or as text. After each landing, train or express, the lander SHALL lift every hold whose ref cause `main` now contains (a branch or commit an ancestor of `main`, a change archived or approved on `main`), requeue its entry with its first queued time, and record `unheld` with the landing. A hold whose cause is text SHALL stay until it is lifted by hand. A code loop SHALL not hold a task on a waiting run (`coding-loop/FR-363`) that it supersedes itself (`coding-loop/FR-1946`): at its start, before it reads which runs wait, it SHALL withdraw each waiting run whose change has a newer code loop than the run's own, and run the task.

#### Scenario: a hold on a branch lifts when it lands {#coding-loop/FR-954/S1}
- **GIVEN** an entry held with the cause `lane/fix` and a train that lands `lane/fix`
- **WHEN** the landing is recorded
- **THEN** the entry is queued again at its first queued time and the record names the train

#### Scenario: a text hold stays {#coding-loop/FR-954/S2}
- **GIVEN** an entry held with the cause text `owner decision pending`
- **WHEN** any train lands
- **THEN** the entry stays held

#### Scenario: a loop lifts a hold on a run it supersedes {#coding-loop/FR-954/S3}
- **GIVEN** change `x` whose loop ended `failed` with its run of task 2.1 waiting on an ask
- **WHEN** a new code loop of `x` starts
- **THEN** it records no `held` event, the waiting run is withdrawn as superseded by the new loop, and the new loop runs task 2.1
