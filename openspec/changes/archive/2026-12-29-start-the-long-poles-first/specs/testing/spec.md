## ADDED Requirements

### Requirement: `testing/FR-1360` - the long poles of a step start first

A test step's queue SHALL start every item whose predicted time is at least the long-pole share of the step's predicted wall time (the larger of the predicted total over the lane cap and the longest item) before every other item except items of rank 0, the long poles longest first and the rest in the order of `testing/FR-1243`. The share SHALL be the `long_pole:` test setting, one half when unset, and a share of 0 SHALL keep the order of `testing/FR-1243` unchanged. The step's start line SHALL name each item it moved ahead with its predicted time. When two steps share one slot pool, a free slot SHALL go to the waiting item with the longest prediction across both steps, the same long-pole rule applied to their joined queues.

#### Scenario: a far long pole starts before near short items {#testing/FR-1360/S1}
- **GIVEN** items of rank 1 (60 s), rank 2 (90 s) and rank `:last` (400 s), a lane cap of 2 and no `long_pole:` setting
- **WHEN** the queue is ordered
- **THEN** the 400 s item is first, then the rank 1 and rank 2 items

#### Scenario: a rank-0 item still starts first {#testing/FR-1360/S2}
- **GIVEN** a rank 0 item of 20 s, a rank `:last` item of 400 s and a rank 1 item of 50 s
- **WHEN** the queue is ordered
- **THEN** the order is the rank 0 item, the 400 s item, the rank 1 item

#### Scenario: items under the share keep the rank order {#testing/FR-1360/S3}
- **GIVEN** a predicted total of 1600 s on 4 lanes (a wall of 400 s), items of 150 s at rank `:last` and 100 s at rank 1
- **WHEN** the queue is ordered
- **THEN** the 100 s item precedes the 150 s item and the start line names no pole

#### Scenario: several long poles go longest first {#testing/FR-1360/S4}
- **GIVEN** a predicted wall of 400 s and long poles of 250 s at rank 2 and 380 s at rank `:last`
- **WHEN** the queue is ordered
- **THEN** the 380 s item precedes the 250 s item, and both precede every other item but rank 0

#### Scenario: the setting turns it off and the start line names the poles {#testing/FR-1360/S5}
- **GIVEN** the items of S1, once with `long_pole: 0` and once unset
- **WHEN** each step starts
- **THEN** with `long_pole: 0` the order is that of `testing/FR-1243` and the start line names no pole; unset, the start line names the 400 s item and its predicted time

#### Scenario: two steps on one slot pool start the longer item first {#testing/FR-1360/S6}
- **GIVEN** two steps sharing a pool of 2 slots, the first with ten items of 60 s, the second with one item of 1400 s
- **WHEN** both steps start together
- **THEN** the 1400 s item holds a slot from the first admission
