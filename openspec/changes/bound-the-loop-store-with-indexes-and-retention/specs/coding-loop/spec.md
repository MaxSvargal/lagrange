## ADDED Requirements

### Requirement: `coding-loop/FR-10236` - the loop store has the indexes its reads use and sheds what no reader needs

The loop store SHALL carry an index for each filter its read actions use on
`events`, `holds`, `task_runs`, `loops` and `items`, created by a migration that
is a no-op where the index exists. Once per UTC day the watch tick SHALL remove,
in the database, the events older than 14 days that no waiting, running or
stalled run owns, the items closed over 7 days ago (a digest item stays, it keeps
its commit single) and the holds lifted over 14 days ago.

#### Scenario: the hot reads scan an index {#coding-loop/FR-10236/S1}
- **GIVEN** the loop store after its migrations, with `enable_seqscan` off
- **WHEN** the plan of each hot read of events, holds, task runs, loops and items is asked
- **THEN** every plan names an index scan and every named index exists in `pg_indexes`

#### Scenario: the daily tick prunes the windows {#coding-loop/FR-10236/S2}
- **GIVEN** an event 20 days old, one 3 days old, one 20 days old of a waiting run, an item closed 8 days ago, a digest closed 8 days ago and a hold lifted 15 days ago
- **WHEN** the tick prunes twice on the same UTC day
- **THEN** the first prune removes the old event, the closed item and the hold and keeps the others, and the second does nothing
