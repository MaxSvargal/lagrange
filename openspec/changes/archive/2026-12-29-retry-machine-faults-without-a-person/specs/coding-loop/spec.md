## ADDED Requirements

### Requirement: `coding-loop/FR-10465` - the watch retries a machine park with backoff and folds spent ones by cause

A run parked with a machine kind SHALL be retried by the watch once `machine_backoff_minutes` times two to the power of the task's tries passed since the park, whatever the steward's policy, as well as on a moved base (`coding-loop/FR-795`), up to `machine_retries` tries of the task (loop `health:` config, default 2 and 15). A park on a seat, build-root or load fault (`not_ready`, `build_race`, `unreachable`, `seat_output`, `load_red`) SHALL have the kind `harness`. Past its tries, the watch SHALL keep one orchestrator item `machine:CAUSE` per cause naming every such run, close each such run's own fold item, and close the item once no run of its cause is spent.

#### Scenario: a park past its backoff is retried on an unmoved base {#coding-loop/FR-10465/S1}
- **GIVEN** a change held by one `harness` park on an unmoved base
- **WHEN** the watch ticks at once and again 16 minutes later
- **THEN** the first tick starts nothing and the second withdraws the run "retried after its backoff" and starts the change

#### Scenario: spent retries become one item per cause {#coding-loop/FR-10465/S2}
- **GIVEN** a change whose task 1.1 was retried twice and whose newest loop parked tasks 1.1 and 2.1 with `harness`
- **WHEN** the watch ticks twice
- **THEN** one open item `machine:harness` addressed to the orchestrator names both runs, no fold item stays open, and the change's line names the item

### Requirement: `coding-loop/FR-10466` - the watch withdraws an orphan run of an ended loop

A waiting run with no ask and no hold whose loop has an outcome and finished over 30 minutes before the tick (a parked `waiting` loop, which has no finish time: started) SHALL be withdrawn and its change SHALL start again from its newest loop's branch. The brief's waiting section SHALL count such runs.

#### Scenario: an orphan is withdrawn and counted {#coding-loop/FR-10466/S1}
- **GIVEN** a run waiting with no ask in a loop that ended `waiting`
- **WHEN** the brief is read and the watch ticks 31 minutes later
- **THEN** the brief reads "orphans: 1 waiting run(s)", the run is withdrawn and the change starts

### Requirement: `coding-loop/FR-10467` - a waiting run's change holds no lock

A change whose run waits on an ask or a hold, whose loop was not stopped and that no live loop runs SHALL hold no claim and no lock of the watch; its next start SHALL claim its locks again.

#### Scenario: a waiting change does not block a change on its paths {#coding-loop/FR-10467/S1}
- **GIVEN** approved changes C and D on paths under `lib`, C's loop ended `waiting` with a run on an ask, and the watch's claim on C with the lock `path:lib`
- **WHEN** the watch ticks
- **THEN** D starts and the watch holds no claim on C

### Requirement: `coding-loop/FR-10468` - a delegated ask shape is a steward answer entry

Each open `delegate` ledger entry of a repository SHALL act in the steward's pass as an `answer` entry whose trigger is an `ask` row of that shape (the entry's key) and whose answer is the entry's text; a `done` entry SHALL answer nothing.

#### Scenario: a delegated shape is answered, another is not {#coding-loop/FR-10468/S1}
- **GIVEN** an open `delegate` entry for shape S and ask rows of shapes S and T
- **WHEN** the steward passes
- **THEN** it answers the S row with the entry's text and leaves the T row

### Requirement: `coding-loop/FR-10469` - a change hold is read again when its pins or cited files move

A run held on a change (`waits_on_change`) SHALL be withdrawn, so its coder reads its evidence again, once `mix.lock` or a file its evidence cites has a commit on the base at or after the hold, with the reason naming the moved path.

#### Scenario: a pin moves under a change hold {#coding-loop/FR-10469/S1}
- **GIVEN** a run held on `change:x` and a base that then commits `mix.lock`
- **WHEN** the watch ticks before and after the commit
- **THEN** the first tick keeps the run held and the second withdraws it "the hold change:x is read again: mix.lock moved on the base" and starts its change

### Requirement: `coding-loop/FR-10470` - a task whose last two coder turns edited nothing on one tree gets no third turn

Before a coder turn of a task, answered or not, the runner SHALL read the task's two newest events among its coder `turn` events and its `no_edit_twice` events. When both are `turn` events with `edited: false` and the same `tree`, the tree the turn started on, and the worktree holds that tree now, the runner SHALL start no turn: it SHALL record a `no_edit_twice` event and park the run on an ask that names the tree and each turn's session and closing-note line, for the person or the orchestrator to answer. An answer to that ask SHALL start the next turn, as the newest event is then the `no_edit_twice` one. Each coder `turn` event SHALL record `tree` and `note`, the first line of its closing note's `not_done`, `next` or `done`.

#### Scenario: the third turn on an unchanged tree waits on an ask {#coding-loop/FR-10470/S1}
- **GIVEN** a task whose check stays red and whose coder turns, each started by an answer, edit nothing
- **WHEN** the third turn would start
- **THEN** no turn starts, the run waits on an ask naming both earlier notes, and the answer to it starts one turn

#### Scenario: a turn that edits keeps the next turn {#coding-loop/FR-10470/S2}
- **GIVEN** the task of S1 whose second turn writes a file
- **WHEN** the next answer comes
- **THEN** the third turn starts
