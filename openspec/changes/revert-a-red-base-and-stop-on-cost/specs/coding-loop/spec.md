## ADDED Requirements

### Requirement: `coding-loop/FR-030` — the loop reverts the change that turned the base red

The watch SHALL run the base check of `coding-loop/FR-021` on each new
base head; that check, or a start's preflight finding the base red, SHALL
start the red-base handling. The loop SHALL first rerun the failing tests
with `Gatehouse.Tests.Repeat`; a test that passes on a rerun is a flake,
and the loop SHALL ask a person to tag it for quarantine and revert
nothing. Otherwise, holding the merge lock, the loop SHALL bisect over the
base heads recorded by `coding-loop/FR-032` after the last green one,
running only the failing steps in a scratch worktree. When the first red
head is a finish the loop made, the loop SHALL revert that change's
commits in one commit made as `runner` and land it (`coding-loop/FR-032`)
within the same hold of the merge lock. A change a person approved SHALL come back
approved, holding the failing findings for its next run; a change a rule
approved SHALL come back a draft, parked for a person
(`coding-loop/FR-029` counts the revert). The next run of a reverted
change SHALL start from the base and revert the revert first, parking
with an ask when that conflicts. A revert that conflicts SHALL leave the
base unchanged and park with an ask naming the file. A first red head the
loop did not make SHALL NOT be reverted: the loop SHALL ask, naming the
commit and the failing step. A change reverted a second time SHALL park
with an ask. `loop: [revert_red_base: false]` SHALL leave only the ask.

#### Scenario: a merge that broke the base {#coding-loop/FR-030/S1}
- **GIVEN** a green recorded head, then two finishes, after the second of which the base check fails
- **WHEN** the watch reads the base
- **THEN** the base gains one runner commit reverting the second change, its finish gate passes, and the change is approved again holding the failing finding

#### Scenario: a flaky test {#coding-loop/FR-030/S2}
- **GIVEN** a test that failed on the base and passes on a rerun
- **WHEN** the loop handles the red base
- **THEN** nothing is reverted, and an ask names the test and the quarantine tag to add

#### Scenario: a person's commit {#coding-loop/FR-030/S3}
- **GIVEN** the first red head is a person's commit
- **WHEN** the bisect ends
- **THEN** no commit is reverted, and an ask names the commit and the failing step

#### Scenario: a second revert {#coding-loop/FR-030/S4}
- **GIVEN** a change already reverted once
- **WHEN** its next finish turns the base red again
- **THEN** it is reverted and parked with an ask, and the watch does not start it

#### Scenario: a rule-approved change {#coding-loop/FR-030/S5}
- **GIVEN** the red head is the finish of a change rule `deps` approved
- **WHEN** the loop reverts it
- **THEN** the change is a draft again with an ask for a person, and `deps` is paused

#### Scenario: a revert that conflicts {#coding-loop/FR-030/S6}
- **GIVEN** a later finish edited the same migration as the red change
- **WHEN** the loop reverts the red change
- **THEN** the base is unchanged, and an ask names the conflicting file

#### Scenario: the change runs again {#coding-loop/FR-030/S7}
- **GIVEN** a change the loop reverted and a person left approved
- **WHEN** its next loop starts
- **THEN** its first commit reverts the revert, and its coder receives the stored findings

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) converged or parked tasks of a
stream, the loop SHALL pause the stream when the median tokens per
converged task exceeds `cost_ceiling`, or the share of parked tasks
exceeds `park_ceiling` (default 0.3). A change with no `stream:` SHALL be
a stream of its own. `cost_ceiling` SHALL have no default; unset, only the
parked share is read. The stream SHALL be held (`coding-loop/FR-011`)
naming the number and its ceiling, the watch SHALL start nothing in it,
and only a person's `resume --stream NAME` SHALL lift it.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** four of a stream's last ten tasks parked
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 0.4 and 0.3

#### Scenario: no ceiling {#coding-loop/FR-031/S3}
- **GIVEN** no `cost_ceiling` and a change with no `stream:` whose last ten converged tasks used 900000 tokens each
- **WHEN** the watch reads the base
- **THEN** nothing is held
