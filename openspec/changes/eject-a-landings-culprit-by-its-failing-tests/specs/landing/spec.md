## ADDED Requirements

### Requirement: `coding-loop/FR-1586` - a red train's culprit is ejected by the selection of its failing tests

When the prepush of a train of more than one entry is red with tests that failed alone (class `real` of `coding-loop/FR-1585`, or the same by the gate's own text), the lander SHALL NOT bisect first. For each entry it SHALL compute, on the train's merged tree in a scratch worktree, the test selection of that entry's own diff (`mix gatehouse.affected --dry-run --explain`, the entry's changed files put back as the train base has them), running no test. When exactly one entry's selection holds a failing test, the lander SHALL hold that entry with step `prepush`, the failing tests and attribution `closure`, and the other entries SHALL form the next train at once, before the queue. The queue SHALL form no train while the search runs, for at most `land: [culprit_wait:]` (default 20 minutes), after which the bisection of `coding-loop/FR-456` decides. A flaky or harness red SHALL NOT be searched.

#### Scenario: one entry hits and is ejected {#coding-loop/FR-1586/S1}
- **GIVEN** a red train of entries `a`, `b` and `c` with test `t` failing alone, and only `b`'s diff in the closure of `t`
- **WHEN** the lander judges the red
- **THEN** `b` is held with step `prepush`, test `t` and attribution `closure`, and `a` and `c` form the next train at once

#### Scenario: a flaky red is not searched {#coding-loop/FR-1586/S2}
- **GIVEN** a red train whose failed tests all passed when rerun alone
- **WHEN** the lander judges the red
- **THEN** no selection runs and the bisection of `coding-loop/FR-456` proceeds

#### Scenario: the search stops at its bound {#coding-loop/FR-1586/S3}
- **GIVEN** a selection that runs longer than `culprit_wait`
- **WHEN** the bound passes
- **THEN** the search ends, the bisection decides, and the log names the bound

### Requirement: `coding-loop/FR-1587` - several or no hits are decided by focused runs, then interaction, then halves

When more than one entry's selection holds a failing test, or none does, and the check host offers a focused test route, the lander SHALL run only the failing tests on each candidate merged alone on the train base, at most two at once and beside a running prepush only when `coding-loop/FR-1584` admits it. A candidate red alone SHALL be held with attribution `focused`. When every candidate is green alone, the later one in queue order SHALL be held with attribution `interaction` and the rest SHALL form again; a second interaction red repeats the step. A run that cannot judge (exit 75, 124, 137 or a lost host), or no route, SHALL fall back to the bisection of `coding-loop/FR-456`.

#### Scenario: a candidate red alone is held {#coding-loop/FR-1587/S1}
- **GIVEN** three entries that all hit, and focused runs where only `b` is red
- **WHEN** the lander decides
- **THEN** `b` is held `focused` and `a` and `c` form again

#### Scenario: green alone, red together holds the later {#coding-loop/FR-1587/S2}
- **GIVEN** two entries that are green alone and a train red with both
- **WHEN** the lander decides
- **THEN** the later in queue order is held `interaction` and the other forms again

#### Scenario: a run that cannot judge falls back {#coding-loop/FR-1587/S3}
- **GIVEN** a focused run that exits 75
- **WHEN** the lander decides
- **THEN** no entry is held by it and the bisection of `coding-loop/FR-456` proceeds

### Requirement: `coding-loop/FR-1588` - every selection miss is recorded and counted

Every attribution `focused` or `interaction` whose entry's closure did not hold the failing test, and every nightly red of `deployment/FR-295` whose failing tests the landing's own selection skipped, SHALL append the row `date, repository, entry or commit, test, changed files` to the lander's selection-miss record. An attribution `closure` SHALL append none. The landing report SHALL print, per week and repository, the attributions by kind and the miss count, and the recall over 30 days as one minus misses per attributed failing test. A miss row SHALL be answered within two days by a closure fix (a runtime read, a config file, a migration, `priv`, test support or the DSL as a missing input) or a recorded reason.

#### Scenario: a focused ejection that the closure missed writes a row {#coding-loop/FR-1588/S1}
- **GIVEN** an entry held `focused` for test `t` whose diff was not in the closure of `t`
- **WHEN** the hold is recorded
- **THEN** one row names the entry, `t` and the changed files, and the report counts one miss

#### Scenario: a closure ejection writes none {#coding-loop/FR-1588/S2}
- **GIVEN** an entry held `closure`
- **WHEN** the hold is recorded
- **THEN** the selection-miss record is unchanged

#### Scenario: the recall is printed {#coding-loop/FR-1588/S3}
- **GIVEN** 100 attributed failing tests and one miss in 30 days
- **WHEN** the landing report prints
- **THEN** it shows a recall of 99 percent for the repository
