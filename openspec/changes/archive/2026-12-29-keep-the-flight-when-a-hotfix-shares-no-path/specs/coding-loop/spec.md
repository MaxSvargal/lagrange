## ADDED Requirements

### Requirement: `coding-loop/FR-1890` - a hotfix sharing no path with a train in flight keeps the flight

When main moves by a hotfix whose changed paths meet no path of any entry of a train in flight, the queue SHALL merge the new main into the flight and keep gating it, and SHALL write one land-log row `flight_kept` naming the old and new base. On any shared path, a failed merge or a path read that fails, the queue SHALL requeue the train with the reason `base moved`.

#### Scenario: a disjoint hotfix keeps the flight {#coding-loop/FR-1890/S1}
- **GIVEN** a train whose entries change `lib/a.ex`, and a hotfix that adds only `openspec/changes/x/proposal.md`
- **WHEN** main moves and the queue decides
- **THEN** the flight holds a merge of the new main, it is not requeued, and the land log has one `flight_kept` row

#### Scenario: a shared path requeues {#coding-loop/FR-1890/S2}
- **GIVEN** the same train and a hotfix that changes `lib/a.ex`
- **WHEN** main moves and the queue decides
- **THEN** the train is requeued with the reason `base moved`

#### Scenario: a failed merge requeues {#coding-loop/FR-1890/S3}
- **GIVEN** a disjoint hotfix whose merge into the flight fails
- **WHEN** the queue decides
- **THEN** the merge is aborted and the train is requeued with the reason `base moved`
