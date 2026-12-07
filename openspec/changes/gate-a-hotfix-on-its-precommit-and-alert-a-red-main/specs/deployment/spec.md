## ADDED Requirements

### Requirement: `deployment/FR-1683` - the train queue lands a hotfix only after a green cheap check of its merged tree

The tracked train queue's `hotfix NAME BRANCH` SHALL refuse a bad name or branch and a branch already in main with exit 2 and a conflicting merge with exit 3 and a `HOTFIX-CONFLICT` line, in the foreground; with `TRAINQ_DRY=1` it SHALL print the check, the push and the prove it would run and change nothing. Otherwise it SHALL go on in the background: push the merged tree (the branch tip when it fast-forwards, else a merge commit) to the mirror as `hotfix/NAME`, log `HOTFIX-CHECK`, and, after the green precommit of `deployment/FR-1932`, run `lagrange-lane-gate REPO step:affected --wait --commit=TIP`. On exit 0 with main unchanged it SHALL push main without force, log `HOTFIX` naming the check, and prove the new main with the full prepush; on exit 1 it SHALL push nothing to main, keep the branch, and log `HOTFIX-RED NAME STEPS TESTS` (comma lists, `-` for none). Main moving during the check, or a refused push of main, SHALL log `HOTFIX-RECHECK` and merge again; it SHALL check again only when main's new commits touch a file the hotfix brings, and otherwise, after a green check, SHALL log `HOTFIX-NORECHECK` and land on that check (the full prove follows). Any other exit SHALL be tried again with no cap, after 30 seconds and from the third try every 300 seconds, logging `HOTFIX-WAIT` once at the third try in a row without a verdict. The prove SHALL use the same loop and end only as `HOTFIX-GREEN`, `HOTFIX-RED` or `HOTFIX-SUPERSEDED`. When the merged diff touches a file the source rules are read from, the check SHALL also run `step:source_rules` over the whole merged tree, and a red there SHALL count as a red check. The `hotfix/NAME` branch SHALL be deleted once its check ends.

#### Scenario: a green check lands, then the prove runs {#deployment/FR-1683/S1}
- **GIVEN** a sandbox whose `lane/a` merges cleanly onto main and a stub gate that answers 0
- **WHEN** `hotfix h1 lane/a` runs and its background job ends
- **THEN** the gate was called, in order, with `precommit --wait --commit=SHA`, `step:affected --wait --commit=SHA` and `prepush --wait --commit=SHA`, main is SHA, `hotfix/h1` is gone, and the log holds `HOTFIX-CHECK h1`, `HOTFIX h1 ... checked: [step:affected of SHA12 green on 178` and `HOTFIX-GREEN h1`

#### Scenario: a red check lands nothing {#deployment/FR-1683/S2}
- **GIVEN** a stub gate that answers 0 to `precommit` and 1 to `step:affected` with two "fails alone on rerun 1 of 3" lines
- **WHEN** `hotfix h2 lane/r` runs
- **THEN** main and `lane/r` are unchanged, `step:affected` was called once and `prepush` never, and the log holds `HOTFIX-RED h2 affected TEST1,TEST2: ... nothing landed, branch lane/r kept`

#### Scenario: no verdict is tried again, never landed unchecked {#deployment/FR-1683/S3}
- **GIVEN** a stub gate that answers 0 to `precommit` and `prepush`, and to `step:affected` 255 four times, then 0
- **WHEN** `hotfix h3 lane/w` runs with the waits set to 1 second
- **THEN** `step:affected` ran five times and the prove once, one `HOTFIX-WAIT h3` line names exit 255, and it precedes the `HOTFIX h3` line

#### Scenario: main moves during the check; the prove is never unproven {#deployment/FR-1683/S4}
- **GIVEN** a stub gate that answers 0 to `precommit` and, to its other calls in order, 75, then 0 after moving main by a commit that edits a file of `lane/b`, then 0, then 2 with a usage line, then 1
- **WHEN** `hotfix h4 lane/b` runs
- **THEN** the log holds `HOTFIX-RECHECK h4`, two `HOTFIX-CHECK h4` lines, `precommit` was called twice, each time before that check's first `step:affected` call, the landing on the moved main, `HOTFIX-RED h4 SHA12: the full prepush of the new main is red` and no `HOTFIX-UNPROVEN`; with `TRAINQ_DRY=1` the plan names `step:affected --wait --commit=` before `prepush --wait --commit=` and main is unchanged

#### Scenario: main moves on files the hotfix does not touch; the green check stands {#deployment/FR-1683/S5}
- **GIVEN** a stub gate that answers 0 to `precommit` and, to its other calls in order, 0 after moving main by a commit that edits only a file `lane/c` does not touch, then 0
- **WHEN** `hotfix h5 lane/c` runs
- **THEN** the gate was called once with `step:affected` and once with `prepush`, the log holds one `HOTFIX-CHECK h5`, a `HOTFIX-RECHECK h5`, a `HOTFIX-NORECHECK h5` and a `HOTFIX h5` line, and main holds both the moved commit and `lane/c`

#### Scenario: a new source rule is checked over the whole tree {#deployment/FR-1683/S6}
- **GIVEN** `lane/s` that adds a source rule which an old file of main breaks, and a stub gate that answers 0 for `precommit` and `step:affected` and 1 for `step:source_rules`
- **WHEN** `hotfix h6 lane/s` runs
- **THEN** the gate was called with `step:affected` and with `step:source_rules` of the merged tree, main is unchanged, and the log holds `HOTFIX-RED h6 source_rules`

### Requirement: `deployment/FR-1684` - the train queue alerts once when main itself is red

The tracked train queue SHALL write `ALERT MAIN-RED REPO TEST main=SHA12 by NAME` to `events.log` once per repository, test and main commit (rows in `main-red.tsv` beside it): for each failing-alone test of a red hotfix prove (each red step as `step:NAME` when it names no test), and for each failing-alone test of a train's or a hotfix check's red that is known red on its base main (`base-red.tsv`, or learned from another train on that main and seat). The read-only `redclass` verb SHALL write none.

#### Scenario: a red prove alerts once per test and main {#deployment/FR-1684/S1}
- **GIVEN** a landed hotfix whose prove answers 1 with "fails alone on rerun 1 of 3: test/async_modules_test.exs:26"
- **WHEN** the prove ends, and `prove` of the same main ends red on the same test
- **THEN** the log holds one `ALERT MAIN-RED lagrange test/async_modules_test.exs main=SHA12 by NAME` line

#### Scenario: a train red on a known base red alerts per main {#deployment/FR-1684/S2}
- **GIVEN** a tab-separated `base-red.tsv` row of `*`, `test/known_test.exs` and `*` and a train gate log with "fails alone: test/known_test.exs:9"
- **WHEN** the train's red is classed on main A, on main B and on main A again, and `redclass` reads the same log
- **THEN** the log holds two `ALERT MAIN-RED lagrange test/known_test.exs` lines, for A and for B; a test not known red on main gives none

### Requirement: `deployment/FR-1932` - a hotfix's merged tree passes its precommit before its selected tests run

The hotfix check of `deployment/FR-1683` SHALL first run
`lagrange-lane-gate REPO precommit --wait --commit=TIP` on the merged tree,
through the same retry loop, and SHALL start `step:affected` (and
`step:source_rules` where `deployment/FR-1683` asks for it) only after
that precommit exits 0. A precommit that exits 1 SHALL count as a red
check: nothing lands, no other gate of that check starts, the branch is
kept, and the log line is `HOTFIX-RED NAME STEPS -`, where STEPS are the
precommit's failed steps. A recheck after main moved SHALL run the
precommit again before the selected tests.

#### Scenario: a red precommit lands nothing and starts no test run {#deployment/FR-1932/S1}
- **GIVEN** a sandbox whose `lane/w` merges cleanly onto main, and a stub gate that answers 1 to `precommit` with a summary row `  boundary.packages  FAILED  12.3` and 0 to everything else
- **WHEN** `hotfix w1 lane/w` runs and its background job ends
- **THEN** the gate was called once, with `precommit --wait --commit=SHA`, main and `lane/w` are unchanged, and the log holds `HOTFIX-RED w1 boundary.packages -`

#### Scenario: a precommit with no verdict is tried again, never skipped {#deployment/FR-1932/S2}
- **GIVEN** the sandbox of S1 and a stub gate that answers 75 to the first two `precommit` calls and 0 to every later call, with `TRAINQ_HOTFIX_RETRY_S=0`
- **WHEN** `hotfix w3 lane/w` runs and its background job ends
- **THEN** `precommit` was called three times before the first `step:affected` call, and main is SHA
