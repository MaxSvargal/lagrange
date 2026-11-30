## ADDED Requirements

### Requirement: `coding-loop/FR-1574` - a train or loop clone registers every configured merge driver and a missing one refuses the merge

After each fetch, the lander SHALL register in each train clone, and a loop host in each loop clone, every row of `Gatehouse.MergeDrivers.config/1`. Before the first merge of a train, and before a loop's merge of main, a check SHALL compare the clone's `merge.NAME.driver` for each configured driver with the config and, for a missing or different one, SHALL refuse the merge with an event naming the driver and the clone.

#### Scenario: a fetch registers the record driver {#coding-loop/FR-1574/S1}
- **GIVEN** a clone whose config holds `merge.tasks` and `merge.regenerate` only
- **WHEN** the lander fetches into it
- **THEN** `merge.record.driver` is set and the clone's config holds every row of the config

#### Scenario: a missing driver is named before the merge {#coding-loop/FR-1574/S2}
- **GIVEN** a clone whose registration is read-only and holds no `merge.record` row
- **WHEN** the lander checks before a train's first merge
- **THEN** it refuses the merge with an event naming `record` and the clone, and no entry is held for a conflict

#### Scenario: twelve records merge without a conflict {#coding-loop/FR-1574/S3}
- **GIVEN** a clone fetched as in S1 and two lanes that each rewrote the `rehearsal.txt` of 12 changes
- **WHEN** the train forms
- **THEN** no conflict remains in those files
