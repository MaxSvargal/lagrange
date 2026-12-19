## ADDED Requirements

### Requirement: `coding-loop/FR-10454` - a landing drops the patches main already holds

Before it merges a branch, the lander SHALL drop each commit of the branch whose patch id the base already holds since the branch's first own commit, rebasing the branch on the base head even when it already descends from it. A branch that descends from the base head and holds no such commit SHALL NOT be rewritten.

#### Scenario: a branch that merged main and holds a copy lands one copy {#coding-loop/FR-10454/S1}
- **GIVEN** a loop branch with tasks 1.1 and 1.2 that merged main after main took a cherry-picked copy of 1.1
- **WHEN** the loop lands the branch
- **THEN** the commits main gains, merges aside, are 1.2 alone, and the original 1.1 is not an ancestor of the merge

#### Scenario: the queue's rebase step drops the copy and leaves a clean branch alone {#coding-loop/FR-10454/S2}
- **GIVEN** the same branch
- **WHEN** the land queue's rebase step runs on it, then runs again
- **THEN** the first run leaves 1.2 alone on the base head, and the second leaves HEAD unchanged

### Requirement: `coding-loop/FR-10455` - a repair-main review reads the repair's diff

The review of a change named `repair-main-SHORT-N` SHALL diff from the red main commit SHORT names to the branch, not from the loop's start point. Another change, or a SHORT the checkout does not hold, SHALL keep the start point.

#### Scenario: a repair started past a stale green is reviewed on its own files {#coding-loop/FR-10455/S1}
- **GIVEN** `origin/green` behind main by a landing of `lib/landed_after_green.ex`, and the repair change of main's head on its `repair/` branch
- **WHEN** the coder writes `lib/fix.ex` and the change finishes
- **THEN** the reviewer's prompt names `lib/fix.ex` and does not name `lib/landed_after_green.ex`

### Requirement: `coding-loop/FR-10456` - each landed batch of tasks is reviewed

Each landing of converged tasks before a change's last task (`coding-loop/FR-10175`) SHALL get one review over the diff the landing merged. Each blocking finding SHALL become one repair run of the change, recorded `batch_repair`, whose commit lands with the change's next landing. A review with no blocking finding SHALL start nothing.

#### Scenario: a blocking finding on a landed batch runs a repair {#coding-loop/FR-10456/S1}
- **GIVEN** a change whose task 1.1 converges while task 1.2 waits on a person
- **WHEN** 1.1 lands and the reviewer blocks with a finding on `lib/c1.ex:1`
- **THEN** a `batch_reviewed` event names the landing's merge and the verdict `block`, the reviewer's prompt holds the batch's files only, and a repair run of the change converges with the finding in its prompt
