## MODIFIED Requirements

### Requirement: `coding-loop/FR-2070` - a superseded failed landing leaves the queue

The watch SHALL take out of the land queue each entry whose newest landing outcome failed and that no waiting hand-off (`coding-loop/FR-155`) names, SHALL remove its lane and SHALL keep its branch. An entry under the train's intake prefix SHALL be left to the intake. An entry whose recorded owner is a live process SHALL stay in the queue with its lane: its lane is the slot of the run that lands one task (`coding-loop/FR-10309`), and that run settles it.

#### Scenario: a failed entry a newer hand-off of its change took over leaves the queue {#coding-loop/FR-2070/S1}
- **GIVEN** a queued hand-off whose lane is gone and whose landing failed, and a newer hand-off of the same change
- **WHEN** the watch settles the hand-offs
- **THEN** the land queue is empty

#### Scenario: a failed entry whose run still lives {#coding-loop/FR-2070/S2}
- **GIVEN** a queued entry that names a live process as its owner and whose landing failed, and a newer hand-off of the same change
- **WHEN** the watch settles the hand-offs
- **THEN** the entry stays in the land queue and its lane stays on disk
