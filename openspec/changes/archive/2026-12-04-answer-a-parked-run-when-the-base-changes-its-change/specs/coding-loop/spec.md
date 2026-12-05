## ADDED Requirements

### Requirement: `coding-loop/FR-797` - the watch answers a parked run when the base changes its change

A run that parks SHALL record the base commit it held. On each tick, for each waiting run with an undecided ask whose base commit now differs from the recorded one in the run's change directory (`openspec/changes/<change>/`) and is not an ancestor of the run's branch, the watch SHALL record a decision on that ask by actor `rule:base-changed` naming the base commit, up to five commits and the changed paths. The decision SHALL be delivered as any recorded answer, so the base is merged into the run's branch before the coder's turn. The watch SHALL record at most one such decision per run and base commit, and none when `loop: [base_changed_answer: false]`.

#### Scenario: an approval landing on the base resumes the run {#coding-loop/FR-797/S1}
- **GIVEN** a run parked on task 1.1 asking for an approved contract, and the base then gains a commit that changes `openspec/changes/<change>/.openspec.yaml`
- **WHEN** the watch ticks
- **THEN** the ask holds a decision by `rule:base-changed` naming that commit and path, the delivery merges the base into the branch, and the coder's turn starts on a branch that holds the commit

#### Scenario: a base move outside the change answers nothing {#coding-loop/FR-797/S2}
- **GIVEN** the same parked run and a base commit that changes only files outside the change directory
- **WHEN** the watch ticks
- **THEN** the ask stays undecided

#### Scenario: one answer per base commit {#coding-loop/FR-797/S3}
- **GIVEN** a run answered by `rule:base-changed` at base B that parks again with the same ask
- **WHEN** the watch ticks twice more with the base still at B
- **THEN** no further decision is recorded on the run

### Requirement: `coding-loop/FR-798` - a resumed run records what base it got

Every delivery of an answer SHALL record exactly one of `base_merged`, `base_current` (the base is already in the branch) or `base_skipped` with its reason, and the first prompt of the resumed turn SHALL name it with the base commit.

#### Scenario: an answer over an unchanged base says so {#coding-loop/FR-798/S1}
- **GIVEN** a parked run whose branch already holds the base, answered "merge main"
- **WHEN** the answer is delivered
- **THEN** one `base_current` event names the base commit and the turn's first prompt says the base is already in the branch

#### Scenario: a dirty worktree is named {#coding-loop/FR-798/S2}
- **GIVEN** a parked run whose worktree has an uncommitted file and a base that moved
- **WHEN** an answer is delivered
- **THEN** one `base_skipped` event names the uncommitted path and the turn's first prompt says the base was not brought and why
