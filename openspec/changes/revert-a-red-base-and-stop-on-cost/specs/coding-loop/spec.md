## ADDED Requirements

### Requirement: `coding-loop/FR-030` — the loop reverts the merge that turned the base red

The loop SHALL record each base commit the configured gate passed on.
When the gate fails on the base, the loop SHALL rerun the failing steps
once; a step that passes on the rerun SHALL be reported to the
quarantine step and nothing SHALL be reverted. Otherwise, holding the
merge lock, the loop SHALL bisect the first-parent commits after the last
green commit, running only the failing steps. When the first red commit
belongs to a finish the loop made, the loop SHALL revert that change's
commits in one commit, run the gate on it, and fast-forward the base;
the change SHALL be open and approved again with the failing findings as
its repair. A change reverted a second time SHALL park with an ask. A
first red commit the loop did not make SHALL NOT be reverted: the loop
SHALL ask, naming the commit and the findings. `revert_red_base: false`
SHALL turn the revert off and leave only the ask.

#### Scenario: a merge that broke the base {#coding-loop/FR-030/S1}
- **GIVEN** a green base, then two loop merges, the second of which fails a step
- **WHEN** the watch finds the base red
- **THEN** the base gains one revert commit of the second change, its gate passes, and the second change is approved again holding the failing finding

#### Scenario: a flaky step {#coding-loop/FR-030/S2}
- **GIVEN** a step that failed on the base and passes on its rerun
- **WHEN** the loop handles the red base
- **THEN** nothing is reverted, and the step is reported to the quarantine

#### Scenario: a person's commit {#coding-loop/FR-030/S3}
- **GIVEN** the first red commit is a person's
- **WHEN** the bisect ends
- **THEN** no commit is reverted, and an ask names the commit and the failing step

#### Scenario: a second revert {#coding-loop/FR-030/S4}
- **GIVEN** a change already reverted once
- **WHEN** its next merge turns the base red again
- **THEN** it is reverted and parked with an ask, and the watch does not start it

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) converged or parked tasks of a
stream, the loop SHALL pause the stream when the median tokens per
converged task exceeds `cost_ceiling`, or the share of parked tasks
exceeds `park_ceiling` (default 0.3). The pause SHALL name the number and
its ceiling, the watch SHALL start nothing in the paused stream, and only
`resume` from a person SHALL lift it.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is paused naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** four of a stream's last ten tasks parked
- **WHEN** the watch reads the base
- **THEN** the stream is paused naming 0.4 and 0.3
