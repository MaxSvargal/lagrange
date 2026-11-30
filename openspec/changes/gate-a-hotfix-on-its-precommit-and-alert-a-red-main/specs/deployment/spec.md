## ADDED Requirements

### Requirement: `deployment/FR-1683` - the train queue lands a hotfix only after a green cheap check of its merged tree

The tracked train queue's `hotfix NAME BRANCH` SHALL refuse a bad name or branch and a branch already in main with exit 2 and a conflicting merge with exit 3 and a `HOTFIX-CONFLICT` line, in the foreground; with `TRAINQ_DRY=1` it SHALL print the check, the push and the prove it would run and change nothing. Otherwise it SHALL go on in the background: push the merged tree (the branch tip when it fast-forwards, else a merge commit) to the mirror as `hotfix/NAME`, log `HOTFIX-CHECK`, and run `lagrange-lane-gate REPO step:affected --wait --commit=TIP`. On exit 0 with main unchanged it SHALL push main without force, log `HOTFIX` naming the check, and prove the new main with the full prepush; on exit 1 it SHALL push nothing to main, keep the branch, and log `HOTFIX-RED NAME STEPS TESTS` (comma lists, `-` for none). Main moving during the check, or a refused push of main, SHALL log `HOTFIX-RECHECK` and merge again; it SHALL check again only when main's new commits touch a file the hotfix brings, and otherwise, after a green check, SHALL log `HOTFIX-NORECHECK` and land on that check (the full prove follows). Any other exit SHALL be tried again with no cap, after 30 seconds and from the third try every 300 seconds, logging `HOTFIX-WAIT` once at the third try in a row without a verdict. The prove SHALL use the same loop and end only as `HOTFIX-GREEN`, `HOTFIX-RED` or `HOTFIX-SUPERSEDED`. When the merged diff touches a file the source rules are read from, the check SHALL also run `step:source_rules` over the whole merged tree, and a red there SHALL count as a red check. The `hotfix/NAME` branch SHALL be deleted once its check ends.

#### Scenario: a green check lands, then the prove runs {#deployment/FR-1683/S1}
- **GIVEN** a sandbox whose `lane/a` merges cleanly onto main and a stub gate that answers 0
- **WHEN** `hotfix h1 lane/a` runs and its background job ends
- **THEN** the gate was called with `step:affected --wait --commit=SHA` and then `prepush --wait --commit=SHA`, main is SHA, `hotfix/h1` is gone, and the log holds `HOTFIX-CHECK h1`, `HOTFIX h1 ... checked: [step:affected of SHA12 green on 178` and `HOTFIX-GREEN h1`

#### Scenario: a red check lands nothing {#deployment/FR-1683/S2}
- **GIVEN** a stub gate that answers 1 with two "fails alone on rerun 1 of 3" lines
- **WHEN** `hotfix h2 lane/r` runs
- **THEN** main and `lane/r` are unchanged, the gate was called once, and the log holds `HOTFIX-RED h2 affected TEST1,TEST2: ... nothing landed, branch lane/r kept`

#### Scenario: no verdict is tried again, never landed unchecked {#deployment/FR-1683/S3}
- **GIVEN** a stub gate that answers 255 four times, then 0 twice
- **WHEN** `hotfix h3 lane/w` runs with the waits set to 1 second
- **THEN** the check ran five times and the prove once, one `HOTFIX-WAIT h3` line names exit 255, and it precedes the `HOTFIX h3` line

#### Scenario: main moves during the check; the prove is never unproven {#deployment/FR-1683/S4}
- **GIVEN** a stub gate that answers 75, then 0 after moving main by a commit that edits a file of `lane/b`, then 0, then 2 with a usage line, then 1
- **WHEN** `hotfix h4 lane/b` runs
- **THEN** the log holds `HOTFIX-RECHECK h4`, two `HOTFIX-CHECK h4` lines, the landing on the moved main, `HOTFIX-RED h4 SHA12: the full prepush of the new main is red` and no `HOTFIX-UNPROVEN`; with `TRAINQ_DRY=1` the plan names `step:affected --wait --commit=` before `prepush --wait --commit=` and main is unchanged

#### Scenario: main moves on files the hotfix does not touch; the green check stands {#deployment/FR-1683/S5}
- **GIVEN** a stub gate that answers 0 after moving main by a commit that edits only a file `lane/c` does not touch, then 0
- **WHEN** `hotfix h5 lane/c` runs
- **THEN** the gate was called once with `step:affected` and once with `prepush`, the log holds one `HOTFIX-CHECK h5`, a `HOTFIX-RECHECK h5`, a `HOTFIX-NORECHECK h5` and a `HOTFIX h5` line, and main holds both the moved commit and `lane/c`

#### Scenario: a new source rule is checked over the whole tree {#deployment/FR-1683/S6}
- **GIVEN** `lane/s` that adds a source rule which an old file of main breaks, and a stub gate that answers 0 for `step:affected` and 1 for `step:source_rules`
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

### Requirement: `deployment/FR-1685` - the lane gate seats a hotfix check ahead of lane runs

`lagrange-lane-gate` SHALL treat an attached run whose `--commit` is the tip of the mirror's `hotfix/NAME` branch, with the tip of the mirror's default branch as its ancestor, as it treats a prove of the default branch's tip: exempt from the light-seat refusal, waiting with no bound for the next free seat, and ahead of every other claim while it waits, for the two oldest such runs (by the push time of their `hotfix/NAME` branch); a third and later one SHALL be claimed as any run until one of the two ends. A commit that is not such a tip, or whose branch no longer descends from the default branch's tip, SHALL be claimed as any run is.

#### Scenario: a hotfix check waits for the next seat and goes first {#deployment/FR-1685/S1}
- **GIVEN** a local play's lane gate with every heavy seat but the light one taken, a mirror branch `hotfix/h1` one commit over main, and a queued lane claim
- **WHEN** `step:affected --wait --commit=TIP` of `hotfix/h1` is claimed, and a seat frees
- **THEN** it is not refused with 75, the lane claim is refused while it waits, and it takes the freed seat; the same call for a commit of a lane branch is refused as before

#### Scenario: only the two oldest hotfix checks go first {#deployment/FR-1685/S2}
- **GIVEN** a local play's lane gate with every heavy seat taken, three mirror branches `hotfix/h1`, `hotfix/h2` and `hotfix/h3` pushed in that order, and a queued lane claim
- **WHEN** the three checks are claimed and two seats free one after the other
- **THEN** `h1` and `h2` take the freed seats ahead of the lane claim, and `h3` waits behind the lane claim as any run
