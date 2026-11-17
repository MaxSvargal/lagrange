## ADDED Requirements

### Requirement: `deployment/FR-393` - one prepush runs per repository and branch

A start SHALL record the repository (`PREPUSH_REPO`) beside the branch of its run. A start of a branch other than `main` SHALL be refused, exit 2 and start or enqueue nothing, while a run of the same repository and branch whose sha is neither the new sha nor an ancestor of it is queued or running; the refusal SHALL name that run's unit and the `lagrange-prepush --wait SHORT` command. With `--supersede`, the start SHALL instead cancel that run as `deployment/FR-318` cancels an ancestor, exit file 130 and `superseded by <short>` in its log, and start the new one. A start of a sha whose run is queued or running, on any branch including `main`, SHALL print `attached to <short>` and that run's handle, wait on it as `--wait` does and exit with its exit code, and SHALL NOT enqueue, start a unit or remove any of that run's files.

#### Scenario: a sibling start is refused {#deployment/FR-393/S1}
- **GIVEN** a running prepush of commit A on branch `lane` of repository `resher`
- **WHEN** a start arrives for commit B on `lane` of `resher`, where B is not a descendant of A
- **THEN** it exits 2 naming `lagrange-prepush-<A>` and `lagrange-prepush --wait <A>`, no unit or queue entry for B exists, and A's run goes on

#### Scenario: a sibling start supersedes on request {#deployment/FR-393/S2}
- **GIVEN** the run of S1
- **WHEN** the start for B runs with `--supersede`
- **THEN** A's exit file holds 130, A's log ends with `superseded by <B>`, and a unit for B starts

#### Scenario: a same-sha start attaches {#deployment/FR-393/S3}
- **GIVEN** a running prepush of commit A whose log holds 200 lines, once on branch `lane` and once on `main`
- **WHEN** a start arrives for A on the same branch
- **THEN** it prints `attached to <A>` with A's unit, log and exit file, the log still holds its 200 lines, exactly one unit for A is active, and when A ends with exit 3 the start exits 3

#### Scenario: another repository's branch of one name is not the same branch {#deployment/FR-393/S4}
- **GIVEN** a running prepush of commit A on branch `lane` of repository `resher`
- **WHEN** a start arrives for commit C on branch `lane` of repository `lagrange`
- **THEN** it is not refused and a unit for C starts

#### Scenario: a queued sibling is refused too {#deployment/FR-393/S5}
- **GIVEN** a heavy-run queue, every seat busy and a queued run of commit A on branch `lane`
- **WHEN** a start arrives for a sibling commit B on `lane`
- **THEN** it exits 2 naming A's queue id, and the queue holds one entry for `lane`

#### Scenario: a queued sibling is superseded on request {#deployment/FR-393/S6}
- **GIVEN** the queued run of S5
- **WHEN** the start for B runs with `--supersede`
- **THEN** `mix gatehouse.heavy wait` on A's id exits 130, A's log holds `superseded by <B>`, and B is queued

#### Scenario: a same-sha start on the queue path keeps the run's files {#deployment/FR-393/S7}
- **GIVEN** a heavy-run queue and a queued run of commit A whose `.queue`, `.branch` and `.repo` files exist
- **WHEN** a start arrives for A
- **THEN** it prints `attached to <A>` with A's queue id, the queue holds one entry for A, A's files are unchanged, and the start exits as A exits

### Requirement: `deployment/FR-394` - a wait survives a lost caller

`lagrange-prepush --wait SHORT` SHALL return, each time it runs on a run that ended, the exit code of the run's exit file and the same log tail. `lagrange-prepush --attach [REPO] BRANCH` SHALL print the handle of the newest run of that repository and branch, by the time its branch file was written, and then wait on it as `--wait` does; with no such run it SHALL exit 2 naming the branch. Ending a waiting caller by a signal SHALL leave the run's unit and its files unchanged.

#### Scenario: a second wait returns the same result {#deployment/FR-394/S1}
- **GIVEN** a run of commit A that ended red with exit 3
- **WHEN** `lagrange-prepush --wait <A>` runs twice
- **THEN** both exit 3 and print the same log tail

#### Scenario: attach finds the branch's run {#deployment/FR-394/S2}
- **GIVEN** an ended run of commit A and a later running run of commit B, both on `lane` of `resher`
- **WHEN** `lagrange-prepush --attach resher lane` runs and B ends green
- **THEN** it prints B's handle, not A's, and exits 0

#### Scenario: a killed caller loses nothing {#deployment/FR-394/S3}
- **GIVEN** a running prepush of commit A and a caller blocked in `lagrange-prepush --wait <A>`
- **WHEN** the caller is sent SIGTERM and a new `--wait <A>` runs after the run ends with exit 0
- **THEN** the unit ran to its end, and the new wait exits 0

#### Scenario: attach to a branch with no run {#deployment/FR-394/S4}
- **GIVEN** no run of branch `lane` of `resher`
- **WHEN** `lagrange-prepush --attach resher lane` runs
- **THEN** it exits 2 naming `lane`
