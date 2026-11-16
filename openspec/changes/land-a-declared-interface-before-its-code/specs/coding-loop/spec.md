## ADDED Requirements

### Requirement: `coding-loop/FR-502` - a task that reaches a stub waits on the change that builds it

When a task's turn parks or fails its gate and its closing note's `blocked` text, or the failing gate output of the turn, names `stub: E` for an open change E other than the task's own, the runner SHALL record the park's cause as `dependency` with `change:E` as `cause_ref` (`coding-loop/FR-442`), SHALL raise no ask and open no inbox item for it, and SHALL give it no place in the window of `coding-loop/FR-031` and no part in the alert or hold of `coding-loop/FR-286`. The task SHALL be queued, with the reason `queued after stub of E`, until the base holds no stub naming E or E is archived, and the watch SHALL then queue it again at the first tick that reads so. A task of E itself that reaches a stub naming E SHALL park as its own failure.

#### Scenario: consumers run beside the implementation and wait only where they reach a stub {#coding-loop/FR-502/S1}
- **GIVEN** room for three loops, `ledger-interface` landed with stubs naming `ledger-postings`, and approved `ledger-postings`, `ledger-report` and `ledger-export`, the last two depending on `ledger-interface` only
- **WHEN** the watch ticks, and task 1.2 of `ledger-report` fails its gate with `** (RuntimeError) stub: ledger-postings`
- **THEN** all three changes start on that tick, task 1.2's park records `cause: dependency` and `cause_ref: change:ledger-postings`, no ask or inbox item opens, `status` lists `1.2: queued after stub of ledger-postings`, and the stream's own park share is unchanged

#### Scenario: the stub is replaced {#coding-loop/FR-502/S2}
- **GIVEN** the queued task 1.2 of S1
- **WHEN** `ledger-postings` lands a tree with no stub naming it and the watch ticks
- **THEN** task 1.2 is queued to run again, and `status` no longer lists it as waiting

#### Scenario: a stub of the task's own change {#coding-loop/FR-502/S3}
- **GIVEN** a task of `ledger-postings` whose gate output names `stub: ledger-postings`
- **WHEN** the turn ends
- **THEN** the park's cause is the task's own, as for any failing gate
