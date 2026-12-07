## ADDED Requirements

### Requirement: `coding-loop/FR-2070` - a superseded failed landing leaves the queue

The watch SHALL take out of the land queue each entry whose newest landing outcome failed and that no waiting hand-off (`coding-loop/FR-155`) names, SHALL remove its lane and SHALL keep its branch. An entry under the train's intake prefix SHALL be left to the intake.

#### Scenario: a failed entry a newer hand-off of its change took over leaves the queue {#coding-loop/FR-2070/S1}
- **GIVEN** a queued hand-off whose lane is gone and whose landing failed, and a newer hand-off of the same change
- **WHEN** the watch settles the hand-offs
- **THEN** the land queue is empty
