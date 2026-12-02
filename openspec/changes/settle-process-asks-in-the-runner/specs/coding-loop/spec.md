## ADDED Requirements

### Requirement: `coding-loop/FR-1927` - the runner settles the process asks of its parked runs on each tick

On each tick the watch SHALL read every waiting run of the repository
whose ask is addressed to the orchestrator, holds no recorded answer and
is older than 15 minutes, into one class by the rules of
`coding-loop/FR-1928` to `coding-loop/FR-1931`, and SHALL record that
class's action through the decision store as the runner, with the
surface `runner`, so that one decision wins and the watch delivers it as
any answer. Each action SHALL write one `settled` event with the class,
the action and the reason, and one log line. A run whose ask is a
product question, a change request or an ask escalated to the person
SHALL be left to its addressee. A settled run SHALL NOT be settled again.

#### Scenario: a settled ask is settled once and a fresh ask waits {#coding-loop/FR-1927/S1}
- **GIVEN** a waiting run whose ask is a block that is no block
- **WHEN** the runner settles it at the time of its park, and again an hour later, twice
- **THEN** the first pass does nothing, the second records one answer and one `settled` event, and the third records nothing

#### Scenario: a product question and a change request stay {#coding-loop/FR-1927/S2}
- **GIVEN** a waiting run asking a question about the work and a waiting run whose ask files a change request
- **WHEN** the runner settles an hour later
- **THEN** both runs keep their asks, and the change request stays addressed to the person

### Requirement: `coding-loop/FR-1928` - an ask of a closed task or a gone change is withdrawn

The runner SHALL withdraw a waiting run whose change the base commit no
longer holds under `openspec/changes/`, whose task the base's `tasks.md`
no longer lists, or whose task the base ticks, with the reason
`settled: ` and the fact it read.

#### Scenario: ticked, gone and live tasks {#coding-loop/FR-1928/S1}
- **GIVEN** waiting runs of a task the base ticks, of a task id the base's `tasks.md` lacks, of a change the base lacks, and of an open task
- **WHEN** the runner settles
- **THEN** the first three are withdrawn with `settled: ` reasons and the fourth still waits

#### Scenario: the watch's tick withdraws a stale ask {#coding-loop/FR-1928/S2}
- **GIVEN** a waiting run of a task the base ticks
- **WHEN** the watch ticks
- **THEN** the run is withdrawn with the reason that names the ticked task

### Requirement: `coding-loop/FR-1929` - a moved base is settled by the paths it conflicts in

A base-conflict ask whose conflicted paths are all derived files
(`mix.lock`, `package-lock.json`, a gettext catalogue under
`priv/gettext/`) SHALL be retried once: the run is withdrawn so the
change starts again on the base, where the base rule of
`coding-loop/FR-364` regenerates them. Any other base-conflict ask, and
one whose retry is spent, SHALL be answered with a merge of the base the
coder resolves when the repository's standing setting is
`base_moved: :merge`, and SHALL wait otherwise.

#### Scenario: a conflict in derived files only {#coding-loop/FR-1929/S1}
- **GIVEN** a run parked on a base conflict in `mix.lock` and a catalogue
- **WHEN** the runner settles, then a second run of the task parks on the same ask and the runner settles with no standing setting and then with `base_moved: :merge`
- **THEN** the first run is withdrawn as retried, the second pass leaves the second run, and the third answers it with the merge

#### Scenario: a conflict in code {#coding-loop/FR-1929/S2}
- **GIVEN** a run parked on a base conflict in `lib/app.ex` and `mix.lock`
- **WHEN** the runner settles under `base_moved: :ask` and then under `base_moved: :merge`
- **THEN** the first leaves the run and the second answers it with a merge that names both paths

### Requirement: `coding-loop/FR-1930` - refused commits and harness faults are settled

A run whose task commit was refused with nothing staged SHALL be
withdrawn when its branch already holds the task's commit, answered
`subject: ` and the task line's first clause when the kept commit changes
its parent's tree, and otherwise answered with a resume that names the
empty turn. A run refused on a hook's findings SHALL be answered once
with a resume that names them, then escalated to the person. A run parked
on a harness fault SHALL be retried once, then SHALL open one alert that
names the harness and SHALL keep waiting. A run whose `kind` is a machine
kind of `coding-loop/FR-792` SHALL be left to `coding-loop/FR-795`. A
harness fault (a permission or ownership fault on the checkout, its
`deps` or `_build`, a gate that named no step, a slot with no
dependencies, a build race) SHALL be addressed to the orchestrator and
settled by this rule whatever addressee its ask names. A waiting run whose
ask text is empty SHALL be read as a harness fault: its ask SHALL be
rewritten to the run's last error line and log path, addressed to the
orchestrator, and settled by this rule; the runner SHALL write no new ask
with empty text.

#### Scenario: nothing staged {#coding-loop/FR-1930/S1}
- **GIVEN** three runs refused with nothing staged: one whose branch holds the task's commit, one whose kept commit adds a file, one whose kept commit is empty
- **WHEN** the runner settles
- **THEN** the first is withdrawn, the second is answered `subject: Write the reader`, the third with the empty-turn resume

#### Scenario: a hook's findings {#coding-loop/FR-1930/S2}
- **GIVEN** a run refused on a credo finding
- **WHEN** the runner settles, the run ends, a second run of the task parks on the same ask and the runner settles again
- **THEN** the first is answered with the findings resume and the second is escalated to the person

#### Scenario: a harness fault {#coding-loop/FR-1930/S3}
- **GIVEN** a run parked on a gate that named no step
- **WHEN** the runner settles, a second run of the task parks on the same ask, and the runner settles twice more
- **THEN** the first run is withdrawn as retried, one alert opens naming the gate's log, the second run still waits and the last pass records nothing

#### Scenario: a machine park {#coding-loop/FR-1930/S4}
- **GIVEN** a run parked on a harness fault with the kind `harness`
- **WHEN** the runner settles
- **THEN** it records nothing

#### Scenario: a harness fault addressed to the person {#coding-loop/FR-1930/S5}
- **GIVEN** a run older than 15 minutes, with no `kind`, whose ask is addressed to the person and asks to `chown` the checkout's `deps` and `_build`
- **WHEN** the runner settles
- **THEN** the ask is addressed to the orchestrator, the run is withdrawn as retried on a fresh seat, and no person item for it stays open

#### Scenario: an empty ask {#coding-loop/FR-1930/S6}
- **GIVEN** a run older than 15 minutes, with no `kind`, waiting with an empty ask text, whose log's last error line is `** (File.Error) could not write _build`
- **WHEN** the runner settles, and later a turn of another run parks with no ask text
- **THEN** the first run's ask reads that error line and its log path, is addressed to the orchestrator and is retried once as a harness fault, and the second run's ask is written with its last error line, never empty

### Requirement: `coding-loop/FR-1931` - a coder's free-text block is read into its kind

A `blocked:` ask SHALL be read in this order: one that names an earlier
open task of its change SHALL become the hold `after:TASK` of
`coding-loop/FR-779`; one that names another open change SHALL become
the hold `change:NAME`; one that names only earlier tasks the base ticks
SHALL be answered with a merge of the base; one that says the turn did no
work or leaves the judgement to the runner's check SHALL be answered with
the line that it is no blocker; one over a session's budget or a tool's
time SHALL be answered with a split; a spec gap and a step only a person
or the host's operator takes SHALL be escalated to the person; any other
block SHALL be answered once with a request for its kind, then escalated.

#### Scenario: a block on an earlier open task {#coding-loop/FR-1931/S1}
- **GIVEN** a run of task 1.2 whose ask says task 1.1 has not landed, with 1.1 open
- **WHEN** the runner settles, and later a commit of task 1.1 reaches the base
- **THEN** the run waits with no ask on the hold `after:1.1`, the inbox lists no ask for it, and the hold's lift withdraws it

#### Scenario: a block on another open change {#coding-loop/FR-1931/S2}
- **GIVEN** a run whose ask names the open change `other-change`
- **WHEN** the runner settles
- **THEN** the run is held on `change:other-change`

#### Scenario: budget, spec gap, person and unclassified blocks {#coding-loop/FR-1931/S3}
- **GIVEN** runs whose blocks say a commit cannot finish inside the tool limits, a scenario contradicts another, a person must converge the host, and the reader misbehaves
- **WHEN** the runner settles, and again after a second run of the last task parks on the same ask
- **THEN** the first is answered with a split, the second and third are escalated to the person, the fourth is answered with the request for its kind, and its second run is escalated

### Requirement: `coding-loop/FR-1932` - stale inbox items close on each tick

On each tick the runner SHALL close every open, undecided item addressed
to the orchestrator of the kinds `wait`, `notice`, `in_progress`,
`same_ask`, `spend`, `question` and `ask` that is older than 15 minutes
and names a change the base no longer holds, is the ask item of a run
that no longer waits, or is a `notice` whose `until` or `resume at` time
is past.

#### Scenario: stale and live items {#coding-loop/FR-1932/S1}
- **GIVEN** a `wait` item of a gone change, the ask item of a run, a `notice` whose `until` time is past and a `notice` with no time, all just opened
- **WHEN** the runner closes stale items now, then the run ends and the runner closes stale items an hour later
- **THEN** the first pass closes nothing, the second closes the `wait`, the ask item and the expired `notice`, and the other `notice` stays open
