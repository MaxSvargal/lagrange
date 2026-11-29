## ADDED Requirements

### Requirement: `coding-loop/FR-1933` - the base rule takes the base's lock and keeps both sides of task and measurement files, with no ask row

When merging the base into a branch conflicts, the rule of `coding-loop/FR-364` SHALL take the base's version of a conflicted lock file (`mix.lock`, `package-lock.json`) whatever the branch did to it. It SHALL run the refetch and put what the refetch wrote to the lock into the merge commit. It SHALL keep both sides' lines of a conflicted `tasks.md` or `measurements.md` that no merge driver covers. A conflict in any other file SHALL leave the ask. A base conflict the rule merges SHALL write no `ask` row: the run starts with its `answered` event, and the `rule_answer` row is its notice.

#### Scenario: a lock both sides changed and the task and measurement files {#coding-loop/FR-1933/S1}
- **GIVEN** a branch and a base that each changed `mix.lock`, appended a task line to `tasks.md` and a line to `docs/agents/measurements.md`, with no `.gitattributes`, and a refetch that appends `dep` to the lock
- **WHEN** the rule merges the base into the branch
- **THEN** it answers with rule `lock` for `mix.lock` and `both` for the other two files, and the branch is on the merge commit, whose lock is the base's line and `dep`, whose `tasks.md` holds both task lines, and whose measurements hold both lines

#### Scenario: a conflict in another file {#coding-loop/FR-1933/S2}
- **GIVEN** a branch and a base that both changed `lib/a.ex` and `mix.lock`
- **WHEN** the rule tries the merge
- **THEN** it leaves the ask with `no rule covers lib/a.ex`, and the branch is where it was

#### Scenario: a rule merge writes a notice, not an ask {#coding-loop/FR-1933/S3}
- **GIVEN** a loop whose second task's base merge conflicts only in `docs/agents/measurements.md`
- **WHEN** the runner starts that task
- **THEN** the task runs on a merge that holds both sides' lines, the stream holds one `rule_answer` row of rule `both` and no `ask` row, and no run waits

### Requirement: `coding-loop/FR-1934` - an empty task commit on a HEAD that ticks the task closes it there

When the runner's task commit is refused with "nothing is staged", the worktree is clean and HEAD's `tasks.md` already ticks the task, the runner SHALL close the task with HEAD as its commit. It SHALL record a `rule_answered` event and a `rule_answer` row with rule `committed`, and SHALL write no ask. Any other refusal SHALL park as `coding-loop/FR-606` says.

#### Scenario: the coder committed the work and the tick itself {#coding-loop/FR-1934/S1}
- **GIVEN** a coder turn that writes the task's file, ticks the task and commits both itself
- **WHEN** the check passes and the runner commits the task
- **THEN** the run converges with the branch head as its `closed` commit, one `rule_answered` event and one `rule_answer` row name the rule `committed`, and the stream holds no `ask` row

### Requirement: `coding-loop/FR-1935` - a harness red is checked again twice, then asked once per cause

When the check after a turn ends with environment `harness`, `slot`, `not_ready` or `build_race`, the runner SHALL run the check again on the same tree, up to 2 times, before it judges the turn. The route picks the seat, and the refetch runs first for `not_ready` and `slot`. Each retry SHALL record a `harness_retry` event with its try number and write a `rule_answer` row of rule `harness_retry`, and no ask. A red past the retries SHALL park as `coding-loop/FR-525` says. Its ask SHALL end with `; retried N times; cause: NAME; answer every run of it with mix lagrange.loop answer --cause ID`, where NAME is `deps_lock`, `missing_module`, `db_42P07`, `timeout`, `seat` or the environment kind. `Lagrange.Loop.Causes` and the inbox fold SHALL read every ask of one NAME as one cause and one item, whatever its log and output.

#### Scenario: two harness reds, then green {#coding-loop/FR-1935/S1}
- **GIVEN** a check that answers a harness red twice for the turn's tree, then passes
- **WHEN** the turn ends
- **THEN** the task converges after one coder turn, with two `harness_retry` events (tries 1 and 2), two `rule_answer` rows of rule `harness_retry`, and no `ask` row

#### Scenario: a third red is one ask per cause {#coding-loop/FR-1935/S2}
- **GIVEN** two changes whose checks always answer `** (Mix) the dependencies do not match mix.lock` followed by their own worktree's path
- **WHEN** each loop runs its task
- **THEN** each run parks with kind `harness`, an ask that names the harness fault and ends with `cause: deps_lock`, and two `harness_retry` events, and the inbox holds one cause `harness cause deps_lock` with both runs and one raised item counted twice
