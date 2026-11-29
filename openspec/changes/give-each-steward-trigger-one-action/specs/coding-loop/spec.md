## ADDED Requirements

### Requirement: `coding-loop/FR-1881` - a trigger goes to the first entry whose action holds for it

In each pass the steward SHALL give a trigger row to the first policy entry, in policy order, whose action ran on it, in that pass or an earlier one. A later entry that matches the same trigger SHALL skip it as `taken by ENTRY`: it SHALL call no verb and write no decision row or stream row, and a shadow pass SHALL list the skip. An entry whose action escalated or was skipped SHALL take no trigger, so the next matching entry decides it.

#### Scenario: the first entry that acts takes the trigger, the second never runs {#coding-loop/FR-1881/S1}
- **GIVEN** a policy with two `answer` entries that both match ask rows, the first answering `merge main` and the second `close`, and one ask row
- **WHEN** two passes run, then a shadow pass from the saved state
- **THEN** the ask is answered `merge main` once, the second entry's verb is never called, the decision log holds one start and one result row, and the shadow pass lists the second entry as `taken by` the first

#### Scenario: an entry whose action does not hold leaves the trigger to the next {#coding-loop/FR-1881/S2}
- **GIVEN** a policy whose first entry is a `rerun` matching ask rows and whose second answers them `close`, and one ask row
- **WHEN** a pass runs
- **THEN** the rerun escalates its precondition, no rerun verb runs, and the second entry answers the ask

### Requirement: `coding-loop/FR-1882` - a decide refused as already decided is a skip

When a verb returns the refusal `already decided by ...` of `Lagrange.Loop.Decide`, the steward SHALL write the action's result row as `skipped:` with the refusal, SHALL not take the pair again, and SHALL count it as no failure: no try toward the thrash rule and no failure toward the entry's backoff.

#### Scenario: an already decided ask is a skip and starts no backoff {#coding-loop/FR-1882/S1}
- **GIVEN** one `answer` entry whose verb returns `already decided by steward at ...` and four ask rows of four runs
- **WHEN** a pass runs, then a second pass five minutes later
- **THEN** the first pass calls the verb on all four asks and every result is `skipped:`, the state holds no try and no failing entry, the second pass calls no verb, and the digest holds no `backoff` or `thrash` entry

### Requirement: `coding-loop/FR-1883` - a shadow pass that cannot write the decision log says so once and goes on

A shadow run or pass SHALL check once whether it can write the decision log. When it cannot, its first record SHALL name the log's path and the reason, it SHALL write no decision row, and it SHALL decide every trigger as a shadow pass does, never failing the pass. A log the caller can write, named by `--log PATH`, SHALL take the rows as before.

#### Scenario: a shadow run with an unwritable decision log says so once and decides every trigger {#coding-loop/FR-1883/S1}
- **GIVEN** a policy with two `answer` entries matching ask rows, two ask rows, and a decision log in a directory the account cannot write
- **WHEN** a shadow run passes
- **THEN** its first record is one note naming the log, the other four records decide the two asks (two would act, two taken), no record took a log row, the log does not exist, and no verb ran
