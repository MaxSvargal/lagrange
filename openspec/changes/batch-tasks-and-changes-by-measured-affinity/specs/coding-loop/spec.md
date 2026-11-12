## ADDED Requirements

### Requirement: `coding-loop/FR-347` - a task joins a batch by its affinity to it

`loop: [batch_rule:]` SHALL take `:affinity` (the default) or `:overlap`,
and config load SHALL refuse any other value, and a `loop:
[batch_affinity:]` (default 0.2) outside the range above 0 to 1,
naming the setting and the value. Under `:overlap` the join test of
`coding-loop/FR-051` SHALL hold unchanged. Under `:affinity` a task SHALL
pass the join test when the `:overlap` test passes or when its affinity
to the batch is at least `batch_affinity`, where a write set's keys are
the apps it names, the app each of its paths lies under
(`packages/NAME/` or `apps/NAME/`) and, by its path from the repository
root, every directory between that app's root and each path, and the
affinity is the largest Jaccard index
between the task's keys and the keys of one task already in the batch (0
when either key set is empty). The model, line, cap and budget tests of
`coding-loop/FR-051` and `coding-loop/FR-052` SHALL apply under both
rules, and the `rotated` event of a task the affinity refused SHALL name
its affinity and `batch_affinity`.

#### Scenario: one directory, no shared path and no app {#coding-loop/FR-347/S1}
- **GIVEN** `batch_rule: :affinity`, a change whose contract names no app for tasks 1.1 and 1.2, and 1.1 naming only `packages/lagrange_loop/lib/lagrange/loop/batch.ex` and 1.2 only `packages/lagrange_loop/lib/lagrange/loop/plan.ex`
- **WHEN** the loop runs the change
- **THEN** one coder session runs 1.1 and 1.2

#### Scenario: the old rule refuses the same pair {#coding-loop/FR-347/S2}
- **GIVEN** the tasks of S1 and `batch_rule: :overlap`
- **WHEN** the loop runs the change
- **THEN** 1.2 starts in a new session

#### Scenario: a shared app above the threshold {#coding-loop/FR-347/S3}
- **GIVEN** `batch_rule: :affinity`, 1.1 naming only `packages/lagrange_loop/lib/lagrange/loop/batch.ex` and 1.2 only `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, whose affinity is 2 keys of 6
- **WHEN** the loop runs the change with `batch_affinity: 0.2` and again with `batch_affinity: 0.5`
- **THEN** with 0.2 one session runs both, and with 0.5 1.2 starts in a new session and the `rotated` event names an affinity of 0.33 and `batch_affinity` 0.5

#### Scenario: no shared app or directory {#coding-loop/FR-347/S4}
- **GIVEN** `batch_rule: :affinity`, 1.1 naming only `packages/lagrange_loop/lib/lagrange/loop/batch.ex` and 1.2 only `packages/gatehouse/lib/gatehouse/run.ex`
- **WHEN** 1.1 closes
- **THEN** 1.2 starts in a new session

#### Scenario: affinity never joins less than overlap {#coding-loop/FR-347/S5}
- **GIVEN** every pair of write sets of up to two paths and up to two apps, drawn from six paths in three packages and those three apps
- **WHEN** the join test runs under `:overlap` and under `:affinity` with `batch_affinity: 1.0`
- **THEN** every pair the `:overlap` rule joins is joined by the `:affinity` rule

#### Scenario: a value config refuses {#coding-loop/FR-347/S6}
- **GIVEN** `loop: [batch_rule: :nearest]` in one checkout and `loop: [batch_affinity: 0]` in another
- **WHEN** the loop loads its settings in each
- **THEN** it refuses naming `batch_rule` and `:nearest` in the first and `batch_affinity` and 0 in the second, and no coder turn ran

### Requirement: `coding-loop/FR-348` - the runner picks a change's next task by affinity within its dependency order

Under `batch_rule: :affinity` the run order of `coding-loop/FR-002` and
`coding-loop/FR-051` SHALL be a topological order of each change's open
tasks, built at each task boundary: a task SHALL be ready when every
task it depends on is closed or skipped by the loop, and a task SHALL
depend on every earlier task its `{after: ID ...}` marker names or its
text names by number, every earlier task that shares a path with it, and
every earlier task when either of the two has an empty write set. While a session is open the
runner SHALL take, among the ready tasks of the session's change that
pass the join test of `coding-loop/FR-347`, the one with the highest
affinity to the batch, the earlier in `tasks.md` on a tie; when none
passes, the session SHALL end at the boundary and the next session SHALL
start with the first ready task in `tasks.md` order. The `turn` event of a
task that ran before an earlier open task SHALL name those tasks, and
`mix lagrange.loop run --dry-run` SHALL print its sessions in the order
the runner takes them. Under `:overlap` no task SHALL run before an
earlier open task of its change.

#### Scenario: a later task joins ahead of an unrelated one {#coding-loop/FR-348/S1}
- **GIVEN** `batch_rule: :affinity`, tasks 1.1 and 1.3 naming paths in `packages/lagrange_loop/lib/lagrange/loop/` and 1.2 a path in `packages/gatehouse/lib/gatehouse/`, no marker and no shared path
- **WHEN** the loop runs the change
- **THEN** one session runs 1.1 and then 1.3, a second runs 1.2, and the `turn` event of 1.3 names 1.2

#### Scenario: a marked dependency holds the order {#coding-loop/FR-348/S2}
- **GIVEN** the tasks of S1 with 1.3 marked `{after: 1.2}`
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts, and no `turn` event names a task it ran ahead of

#### Scenario: a shared path is a dependency {#coding-loop/FR-348/S3}
- **GIVEN** tasks 1.1 naming `packages/lagrange_loop/lib/lagrange/loop/batch.ex`, 1.2 naming `packages/gatehouse/lib/gatehouse/run.ex` and `packages/lagrange_loop/lib/lagrange/loop/plan.ex`, and 1.3 naming `packages/lagrange_loop/lib/lagrange/loop/plan.ex`
- **WHEN** the loop runs the change
- **THEN** 1.3 starts after 1.2 closed

#### Scenario: an empty write set is a barrier {#coding-loop/FR-348/S4}
- **GIVEN** tasks 1.1 and 1.4 naming paths in `packages/lagrange_loop/lib/lagrange/loop/`, 1.2 a path in `packages/gatehouse/lib/gatehouse/`, and 1.3 whose write set is empty
- **WHEN** the loop runs the change
- **THEN** 1.4 starts after 1.2 and 1.3 closed

#### Scenario: the dry-run plan shows the same order {#coding-loop/FR-348/S5}
- **GIVEN** the tasks of S1
- **WHEN** a person runs `mix lagrange.loop run --dry-run` under `batch_rule: :affinity` and again under `:overlap`
- **THEN** the first prints session 1 with 1.1 and 1.3 and session 2 with 1.2, and the second prints three sessions in `tasks.md` order

#### Scenario: a task that names an earlier one {#coding-loop/FR-348/S6}
- **GIVEN** the tasks of S1 with 1.3's text reading "extend the function task 1.2 adds"
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts

### Requirement: `coding-loop/FR-349` - changes share a line by the affinity of their app sets

The watch SHALL put startable changes in one line of `coding-loop/FR-038`
when each change's app set and the app set of the line's first change
have a Jaccard index of at least `loop: [line_affinity:]` (default 0.5),
in place of equal app sets; the lock test and `line_tasks` of
`coding-loop/FR-038` SHALL hold unchanged. A dependent change SHALL join a
line under the same test against the line's first change, and its open
dependencies SHALL all be earlier changes of the line, as
`coding-loop/FR-038` states. A change whose contract names no app SHALL
run in a line of its own. Config load SHALL refuse a `line_affinity`
outside the range above 0 to 1, naming the setting and the value.

#### Scenario: overlapping app sets share a line {#coding-loop/FR-349/S1}
- **GIVEN** approved changes C naming `app: stock` and `app: ledger` and D naming `app: stock`, no dependency or lock conflict, 3 and 4 open tasks, and `line_tasks: 12`
- **WHEN** the watch reads the base with the default `line_affinity`
- **THEN** one line runs C and then D

#### Scenario: the equal-set rule by setting {#coding-loop/FR-349/S2}
- **GIVEN** the changes of S1 and `line_affinity: 1.0`
- **WHEN** the watch reads the base
- **THEN** C and D start in two lines

#### Scenario: disjoint app sets {#coding-loop/FR-349/S3}
- **GIVEN** the changes of S1 and a change E naming only `app: billing`
- **WHEN** the watch reads the base
- **THEN** E starts in a line of its own

#### Scenario: a dependent joins by affinity {#coding-loop/FR-349/S4}
- **GIVEN** the changes of S1 with C the line's first change, and a change F depending only on C and naming only `app: ledger`
- **WHEN** the watch reads the base
- **THEN** F runs in C's line after C, and F's branch is cut from C's

### Requirement: `coding-loop/FR-350` - the arm compares the affinity rule with the overlap rule, and `status` says when to go back

`loop: [batch_rotate:]` SHALL take `false`, `true` (the arms of
`coding-loop/FR-254`) or `:rule`; with `:rule` the runner SHALL give each
new coder session an arm in turn, `overlap` first, and a session SHALL
join and pick its tasks under `batch_rule: :overlap` in arm `overlap` and
under `batch_rule: :affinity` in arm `affinity`, each under `batch_tasks`.
`status` SHALL show per arm the coder sessions, the closed tasks, and per
closed task the tokens, the ramp-up and the first-pass share, with the
not-yet-meaningful line of `coding-loop/FR-254`. When each arm holds at
least 6 sessions and 10 closed tasks, and arm `affinity` spent more
tokens per closed task than arm `overlap` or its first-pass share is more
than 10 points lower, `status` SHALL name the removal rule "affinity
batching does not pay" with both arms' figures and the setting `loop:
[batch_rule: :overlap]`.

#### Scenario: the rule arms alternate {#coding-loop/FR-350/S1}
- **GIVEN** `batch_rotate: :rule`, `batch_tasks: 6` and the tasks of `coding-loop/FR-348/S1`
- **WHEN** the loop runs the change
- **THEN** the first session, of arm `overlap`, runs 1.1 alone, the second, of arm `affinity`, runs 1.2, the third, of arm `overlap`, runs 1.3, and each `turn` and `closed` event carries its session's arm

#### Scenario: figures per rule arm {#coding-loop/FR-350/S2}
- **GIVEN** closed events of 7 `overlap` sessions holding 12 tasks at 900000 tokens and 400000 ramp-up per closed task, and of 6 `affinity` sessions holding 20 tasks at 300000 and 120000, both arms at first pass 80%
- **WHEN** a person runs `status`
- **THEN** it shows both arms with their sessions, closed tasks, tokens, ramp-up and first-pass share per closed task, and names no removal rule for them

#### Scenario: a worse affinity arm {#coding-loop/FR-350/S3}
- **GIVEN** closed events of 6 `overlap` sessions holding 10 tasks at 300000 tokens per closed task and first pass 80%, and of 6 `affinity` sessions holding 18 tasks at 350000 and first pass 75%
- **WHEN** a person runs `status`
- **THEN** it names "affinity batching does not pay" with both arms' tokens and first-pass share and the setting `loop: [batch_rule: :overlap]`

#### Scenario: too few sessions to judge {#coding-loop/FR-350/S4}
- **GIVEN** the events of S3 with only 5 `affinity` sessions
- **WHEN** a person runs `status`
- **THEN** it names no removal rule for the arms

#### Scenario: the old rule restored {#coding-loop/FR-350/S5}
- **GIVEN** `batch_rule: :overlap`, no `batch_rotate`, and the tasks of `coding-loop/FR-348/S1`
- **WHEN** the loop runs the change
- **THEN** three sessions run 1.1, 1.2 and 1.3 in `tasks.md` order, and no event carries an arm
