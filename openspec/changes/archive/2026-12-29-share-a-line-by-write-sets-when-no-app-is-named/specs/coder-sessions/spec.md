## MODIFIED Requirements

### Requirement: `coding-loop/FR-051` — the runner batches tasks that share a blast radius into one coder session

The runner SHALL form each batch from open tasks in run order (the order
of `tasks.md` within a change, and the order of the line's changes
across them, `coding-loop/FR-038`) and SHALL NOT reorder tasks to form
one, except as `coding-loop/FR-348` allows. A batch SHALL start with the
first open task that waits on no one and SHALL take each next such task
while all of these hold: its change runs on the same coder model entry
(`coding-loop/FR-022`); when `loop: [batch_tasks:]` is set, the batch
holds fewer than that many tasks (unset by default: the budget alone
bounds a batch); and the session's budget admits it
(`coding-loop/FR-052`). Among the tasks that may run next, the runner
SHALL take first a task whose write set overlaps the batch's or whose
named apps are among the batch's apps, then the task of the highest
affinity (`coding-loop/FR-347`); a task that passes neither test SHALL
still join while the budget admits it. A task in another change SHALL
join only when both changes run in one line. A task's write set SHALL be
the paths its text names in backticks, the test files its change's
contract maps the task's scenario ids to, and the apps the contract
names for those scenarios. With `batch_tasks: 1` every task SHALL start
its own session. Moving to a task of another change SHALL happen at a
task boundary: the runner commits the closed task on its change's
branch, switches the worktree to the next change's branch, and the next
prompt SHALL name that change, its branch, and the files that differ
between the two branches. Each change SHALL keep its own review, finish
gate and landing (`coding-loop/FR-032`).

#### Scenario: overlapping tasks share a session {#coding-loop/FR-051/S1}
- **GIVEN** tasks 1.1, 1.2 and 1.3 whose scenarios all name `app: stock`, each marked `{tokens: 40000}`, and the default `session_tokens`
- **WHEN** the loop runs the change
- **THEN** one coder session runs the three tasks, and the branch holds three task commits and the run events three closing notes

#### Scenario: a task outside the batch's radius {#coding-loop/FR-051/S2}
- **GIVEN** task 1.1 naming only `app: stock`, task 1.2 naming only `app: ledger` and the path `packages/ledger/lib/ledger/entry.ex`, a peak of 90000 after 1.1 and 1.2 marked `{tokens: 60000}`
- **WHEN** 1.1 closes
- **THEN** 1.2 runs in the same session

#### Scenario: the cap {#coding-loop/FR-051/S3}
- **GIVEN** `batch_tasks: 2` and three overlapping tasks the budget admits together
- **WHEN** the loop runs the change
- **THEN** 1.1 and 1.2 run in one session and 1.3 in a new one

#### Scenario: a batch across a line {#coding-loop/FR-051/S4}
- **GIVEN** a line of changes C and D whose scenarios all name `app: stock`, C's last open task 1.2 and D's first 1.1
- **WHEN** C's 1.2 closes
- **THEN** D's 1.1 runs in the same session after the worktree switched to D's branch, its prompt names D, D's branch and the files that differ, and C and D are each reviewed and land on their own

#### Scenario: a repair inside a batch {#coding-loop/FR-051/S5}
- **GIVEN** a batch of tasks 1.1 and 1.2
- **WHEN** 1.1's first check fails and its repair passes
- **THEN** the repair ran in the batch's session, and 1.2 runs in the same session after it

#### Scenario: the nearer task first {#coding-loop/FR-051/S6}
- **GIVEN** a batch holding 1.1 naming only `lib/shop/orders/place.ex`, and tasks 1.2 naming only `lib/billing/invoice.ex` and 1.3 naming only `lib/shop/orders/cancel.ex`, neither waiting on the other, and a budget that admits one more task
- **WHEN** 1.1 closes
- **THEN** 1.3 runs next in the same session, and 1.2 starts in a new one

### Requirement: `coding-loop/FR-349` - changes share a line by the affinity of their app sets

The watch SHALL put startable changes in one line of `coding-loop/FR-038`
when each change's app set and the app set of the line's first change
have a Jaccard index of at least `loop: [line_affinity:]` (default 0.5),
in place of equal app sets; the lock test and `line_tasks` of
`coding-loop/FR-038` SHALL hold unchanged. A dependent change SHALL join a
line under the same test against the line's first change, and its open
dependencies SHALL all be earlier changes of the line, as
`coding-loop/FR-038` states. A change whose contract names no app SHALL
take as its app set the keys of its open tasks' write sets
(`coding-loop/FR-347`), and a change whose contract names no app and whose
open tasks name no path SHALL run in a line of its own. Config load SHALL
refuse a `line_affinity` outside the range above 0 to 1, naming the
setting and the value.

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

#### Scenario: changes of a product that names no app share a line by their paths {#coding-loop/FR-349/S5}
- **GIVEN** approved changes G and H whose contracts name no app, G's 3 open tasks naming only paths under `lib/shop/orders/` and `test/shop/orders/`, H's 4 open tasks naming only paths under `lib/shop/orders/` and `test/shop/`, no dependency or lock conflict, and `line_tasks: 12`
- **WHEN** the watch reads the base with the default `line_affinity`
- **THEN** one line runs G and then H, and a coder session may run H's first task after G's last (`coding-loop/FR-051`)

#### Scenario: a change with no app and no path runs alone {#coding-loop/FR-349/S6}
- **GIVEN** the changes of S5 and a change K whose contract names no app and whose open tasks name no path
- **WHEN** the watch reads the base
- **THEN** K starts in a line of its own
