## ADDED Requirements

### Requirement: `coding-loop/FR-1888` - a held train entry launches one lane from a fixed template and is requeued when it ends DONE

When a train entry is held for a conflict the merge drivers leave, or for a red that fails alone, the queue SHALL start one agent lane for it from a fixed template, kind merge for a conflict and kind fix for a red. The brief SHALL hold the conflict list or the failed-steps block, the entry's branch and head, and the base. The lane SHALL run at the model `land: [held_lane_model:]` names. At most one lane SHALL run per entry, and the start SHALL follow the account window of `coding-loop/FR-904`. When the lane ends DONE and its pushed head descends from the held head, the queue SHALL requeue the entry with its approvals and options and supersede the held row. When the lane fails, or an entry stays held over 30 minutes, the queue SHALL open one item `held:ENTRY`.

#### Scenario: a conflict starts a merge lane {#coding-loop/FR-1888/S1}
- **GIVEN** an entry held on a conflict in `lib/a.ex` with `approve: [c1]` and a fake lane starter
- **WHEN** the queue runs its held pass
- **THEN** one lane of kind merge starts at the configured model with a brief naming `lib/a.ex`, and a second pass starts no second lane

#### Scenario: a red that fails alone starts a fix lane {#coding-loop/FR-1888/S2}
- **GIVEN** an entry held on a red whose failed-steps block names `api.snapshot`
- **WHEN** the queue runs its held pass
- **THEN** one lane of kind fix starts with the block in its brief

#### Scenario: a done lane requeues with approvals {#coding-loop/FR-1888/S3}
- **GIVEN** the lane of S1 ended DONE with a head descending from the held head
- **WHEN** the queue runs its held pass
- **THEN** the entry is queued with the new head and `approve: [c1]`, and the held row is superseded

#### Scenario: a failed lane or an old hold alerts {#coding-loop/FR-1888/S4}
- **GIVEN** a lane that ended failed, and a second entry held 31 minutes with a closed account window
- **WHEN** the queue runs its held pass
- **THEN** one item `held:` opens for each, and no lane starts for the second entry
