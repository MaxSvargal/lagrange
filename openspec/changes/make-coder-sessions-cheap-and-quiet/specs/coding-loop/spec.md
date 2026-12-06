## ADDED Requirements

### Requirement: `coding-loop/FR-1649` - ramp-up and spend holds count price, with the raw sum beside them

A coder turn's `before_first_edit` SHALL be the tokens of its calls before its first edit, each class times its price weight of `coding-loop/FR-453`, and its row SHALL keep the raw sum as `before_first_edit_raw`. The ramp-up of a session in `status` SHALL sum the weighted figure. A spend hold's reason SHALL name the weighted sum and the raw sum; `change_spend:` and `session_spend:` keep counting weighted tokens.

#### Scenario: a reading turn's ramp-up weighs by price {#coding-loop/FR-1649/S1}
- **GIVEN** a turn whose calls before its first edit hold mostly cache reads
- **WHEN** its figures are taken
- **THEN** `before_first_edit` is the price-weighted sum and `before_first_edit_raw` the raw sum

#### Scenario: a spend hold names both sums {#coding-loop/FR-1649/S2}
- **GIVEN** a change whose turns since its last closed task weigh more than its `change_spend:` cap
- **WHEN** the holds are computed
- **THEN** the hold reason names the weighted sum and the raw sum

### Requirement: `coding-loop/FR-1650` - a coder turn ends after a run of rounds without an edit or a commit

A coder turn that passes `idle_rounds:` model rounds without an edit tool, a commit or an in-place edit SHALL receive the stable-point message asking for a partial closing note, SHALL halt 10 rounds later, and its task SHALL continue in a fresh session from its closing note or handoff, up to `repairs:` times. `idle_rounds:` defaults to 22 whatever the session budget (`coding-loop/FR-2068`); `false` turns the cap off; any other value but a positive integer is refused.

#### Scenario: edits and commits move a task, reads do not {#coding-loop/FR-1650/S1}
- **GIVEN** tool uses of Write, a Bash `git commit`, a Bash `sed -i`, a Bash `sed -n`, a Bash `git log` and a Read
- **WHEN** each is judged
- **THEN** the first three move the task and the last three do not

#### Scenario: the round cap's default and its check {#coding-loop/FR-1650/S2}
- **GIVEN** the default settings, `session_tokens: 100000`, `idle_rounds: 30`, `idle_rounds: false` and `idle_rounds: 0`
- **WHEN** the settings are validated
- **THEN** the caps are 22, 22, 30 and none, and 0 is refused

#### Scenario: a turn past the cap hands back and a fresh session continues {#coding-loop/FR-1650/S3}
- **GIVEN** a coder turn that reads past its round cap and ends with a partial closing note
- **WHEN** the runner judges the turn
- **THEN** the overflow is `rounds` and the next turn starts a fresh session from the note

#### Scenario: a turn that keeps reading past the grace halts {#coding-loop/FR-1650/S4}
- **GIVEN** a coder turn that reads 10 rounds past its round cap
- **WHEN** the next call arrives
- **THEN** the turn halts at the `rounds` wall and the task continues in a fresh session

#### Scenario: an edit sets the count back {#coding-loop/FR-1650/S5}
- **GIVEN** a coder turn that edits before each run of rounds reaches the cap
- **WHEN** it runs to its closing note
- **THEN** no round message is delivered and the turn is not halted

### Requirement: `coding-loop/FR-1651` - the coder slot carries quiet tools and the prompt names them

The slot SHALL carry `mix gatehouse.openspec.task CHANGE [ID]`, printing one task's id, text and files; `mix gatehouse.quiet compile|test|format`, printing only errors and warnings with their file and line, failing tests with their file and line, or the files format changed, then one summary line, and exiting with the run's status; and `mix gatehouse.quiet wait FILE`, blocking until no process of the user holds the file open and printing its exit and a bounded tail. The coder prompt's `long_jobs` section SHALL name them.

#### Scenario: the current task, not the whole file {#coding-loop/FR-1651/S1}
- **GIVEN** a `tasks.md` with ticked tasks, an open parent and open subtasks
- **WHEN** `mix gatehouse.openspec.task CHANGE` runs with no id, and with an id
- **THEN** it prints the first open task without open subtasks, or the named one, with its files, and a missing id raises

#### Scenario: compile and test print only problems {#coding-loop/FR-1651/S2}
- **GIVEN** a compile with warnings and an error, and a test run with a failing test
- **WHEN** the quiet tool runs
- **THEN** it prints each problem with its file and line and one summary line, and a failure with no named problem prints its tail

#### Scenario: format prints only changed files {#coding-loop/FR-1651/S3}
- **GIVEN** a tree where format rewrites one file of two
- **WHEN** `mix gatehouse.quiet format` runs
- **THEN** it prints that file and the summary line only

#### Scenario: one blocking wait for a background job {#coding-loop/FR-1651/S4}
- **GIVEN** a background job writing its output file
- **WHEN** `mix gatehouse.quiet wait FILE` runs
- **THEN** it returns once the file is closed and prints its exit and its tail, or at its timeout says the job still runs

### Requirement: `coding-loop/FR-1652` - a task that does not fit a session is split before it starts

A task whose `{tokens: N}` estimate exceeds `session_tokens * soft_share` SHALL be split by a planner turn before its first coder turn, into subtasks each estimated at most the task share, and the runner SHALL record a `presplit` event. A split the plan check refuses SHALL be recorded with its reason and the task SHALL start whole.

#### Scenario: an oversized task is split first {#coding-loop/FR-1652/S1}
- **GIVEN** a task estimated above the soft share on a clean tree
- **WHEN** the runner starts it
- **THEN** a planner turn writes its subtasks, a `presplit` event records them, and the coder works the first subtask

#### Scenario: a refused split starts the task whole {#coding-loop/FR-1652/S2}
- **GIVEN** a task estimated above the soft share whose planner writes no valid subtasks
- **WHEN** the runner starts it
- **THEN** a `presplit` event records `whole` with the reason and the coder works the task

#### Scenario: a task that fits starts without a planner turn {#coding-loop/FR-1652/S3}
- **GIVEN** a task estimated below the soft share
- **WHEN** the runner starts it
- **THEN** no planner turn runs and no `presplit` event is written
