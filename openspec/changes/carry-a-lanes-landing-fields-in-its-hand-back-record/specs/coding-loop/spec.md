## ADDED Requirements

### Requirement: `coding-loop/FR-955` - a lane's hand-back record carries what its landing needs

The hand-back record of `coding-loop/FR-153` SHALL hold a `landing` section with `status` (`done`, or `failed` with its cause), `tip` (the pushed head and the sha the remote returned for the lane branch), `accept` (each person accept script the lane prepared, by path, and whether it ran), `queue` (the enqueue options: change, rehearse list, approve list, priority and repository) and `supersedes` (branches or queue entries it replaces). `mix gatehouse.lane.note` SHALL set each field with the kinds `status`, `accept`, `queue` and `supersedes`. `mix gatehouse.land enqueue --from-handback PATH` SHALL refuse a record whose status is `failed` or whose tip the remote does not hold, naming why, and otherwise SHALL queue the branch with the recorded options and supersede the named entries.

#### Scenario: a done lane queues from its record {#coding-loop/FR-955/S1}
- **GIVEN** a lane record with status `done`, a tip the remote holds, `queue` naming one rehearse change and `supersedes` naming one queued entry
- **WHEN** `mix gatehouse.land enqueue --from-handback PATH` runs
- **THEN** the branch is queued with that rehearse change and the named entry is superseded with the reason naming the record

#### Scenario: a failed lane is refused {#coding-loop/FR-955/S2}
- **GIVEN** a lane record with status `failed` and the cause `gate red on registries`
- **WHEN** the same command runs
- **THEN** nothing is queued and the refusal names the cause

#### Scenario: an unpushed tip is refused {#coding-loop/FR-955/S3}
- **GIVEN** a lane record whose tip differs from the sha the remote holds for its branch
- **WHEN** the same command runs
- **THEN** nothing is queued and the refusal names both shas
