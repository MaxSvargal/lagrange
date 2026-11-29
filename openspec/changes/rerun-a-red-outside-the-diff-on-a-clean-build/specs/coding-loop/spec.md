## ADDED Requirements

### Requirement: `coding-loop/FR-627` - a finding outside the diff's reach is foreign and never reaches the coder

When the runner judges a red check of a task run, it SHALL mark each finding foreign or own. The diff SHALL be every path changed between the fork point with the base and the worktree, committed, staged, unstaged and untracked. The reach SHALL be the projects (directories holding a `mix.exs`) that hold a path of the diff, plus every project whose transitive in-repo path dependencies include one of them; a diff that touches a path matching `loop: [reach: [global:]]`, or a project whose path dependencies cannot be read, SHALL reach the whole tree. A finding's locations SHALL be its `file`, each `packages/<dir>` path in its message, and the project of each in-repo application named by a `could not compile dependency` line; a dependency that is not in the repository SHALL be located in the reach only when the diff touches a `mix.exs` or a `mix.lock`. A finding with at least one location and every location outside the reach SHALL be foreign; any other finding SHALL be own. The coder's prompt SHALL hold only own findings, and only own findings SHALL count toward a repair, a restart and a stall. The `gate_run` event SHALL record the mark of each finding.

#### Scenario: a finding in a package the diff does not reach {#coding-loop/FR-627/S1}
- **GIVEN** a diff that touches only `packages/a` and a red check whose one finding is `source_rules` at `packages/b/lib/x.ex:87`, where `b` does not depend on `a`
- **WHEN** the runner judges the check
- **THEN** the finding is foreign, and no repair, restart or stall is counted for it

#### Scenario: a dependant is in reach {#coding-loop/FR-627/S2}
- **GIVEN** a diff that touches only `packages/a`, a package `c` that depends on `a` by path, and `b` that depends on `c` by path
- **WHEN** a check finds a fault in `packages/b/lib/y.ex`
- **THEN** the finding is own and reaches the coder's prompt

#### Scenario: a location named only in the message {#coding-loop/FR-627/S3}
- **GIVEN** a diff that touches only `packages/a` and two `package_surface` findings with no file, one reading `packages/b: api.snapshot differs` and one reading `packages/a: api.snapshot differs`
- **WHEN** the runner judges the check
- **THEN** the first finding is foreign and the second is own

#### Scenario: a dependency that did not compile {#coding-loop/FR-627/S4}
- **GIVEN** a diff that touches only `packages/a/lib/z.ex`, and one finding naming `could not compile dependency :b_app`, the application of `packages/b`, and another naming `could not compile dependency :expo`
- **WHEN** the runner judges the check
- **THEN** both findings are foreign, and with `packages/a/mix.exs` also in the diff the `:expo` finding is own

#### Scenario: a global path reaches the whole tree {#coding-loop/FR-627/S5}
- **GIVEN** a diff that touches `config/config.exs` and a finding at `packages/b/lib/x.ex`
- **WHEN** the runner judges the check
- **THEN** the finding is own

#### Scenario: a finding with no location {#coding-loop/FR-627/S6}
- **GIVEN** a finding with no file whose message names no package path and no dependency
- **WHEN** the runner judges the check
- **THEN** the finding is own

#### Scenario: a mixed check {#coding-loop/FR-627/S7}
- **GIVEN** a red check after a turn with one own finding and one foreign finding
- **WHEN** the runner judges the turn
- **THEN** the repair prompt holds only the own finding, the repair count rises by one, and the `gate_run` event marks the other finding foreign

### Requirement: `coding-loop/FR-628` - an all-foreign red rebuilds the slot and reruns the check once without a coder turn

When a task run's check, at its start or after a turn, is red, ended neither on the environment nor on a person-owned, gaming or SCR finding, and every finding is foreign (`coding-loop/FR-627`), the runner SHALL start no coder turn for it. It SHALL rebuild the worktree's build cold: remove its dependencies and every project's build, fetch the dependencies offline (`coding-loop/FR-448`) and compile as a slot is prepared, recording a `prepared` event with source `rebuild`. It SHALL then run the same check again, not reused under `coding-loop/FR-526`, record one `foreign_red` event naming the first check's `gate_run`, the rerun's `gate_run` and the outcome, and judge the turn again with the rerun in the first check's place. A green rerun SHALL go on as a green check; a rerun with an own finding SHALL go to the repair ladder with only its own findings; an all-foreign rerun SHALL be decided by `coding-loop/FR-629`. A rebuild SHALL run at most once per task run and tree, and the rebuild and the rerun SHALL count as no repair, no restart and no stall. A rebuild that fails SHALL be a slot fault of `coding-loop/FR-629` with the rebuild's log.

#### Scenario: the rebuild clears the red {#coding-loop/FR-628/S1}
- **GIVEN** a turn after which the check is red with two foreign findings, and a rebuild after which the same check passes
- **WHEN** the runner judges the turn
- **THEN** no coder turn starts, a `prepared` event has source `rebuild`, a `foreign_red` event has outcome `cleared`, and the task goes on as after a green check

#### Scenario: the rerun finds the task's own fault {#coding-loop/FR-628/S2}
- **GIVEN** an all-foreign red and a rerun after the rebuild that fails with one own finding
- **WHEN** the runner judges the turn again
- **THEN** a repair turn starts whose prompt holds only that finding

#### Scenario: the red stands after the rebuild {#coding-loop/FR-628/S3}
- **GIVEN** a turn that moved no line after a check red with three findings, all in packages the diff does not reach, and a rerun that fails the same way
- **WHEN** the runner judges the turn
- **THEN** no second coder turn starts, the task does not stall as `the turn moved no line`, and `coding-loop/FR-629` decides the run

#### Scenario: one rebuild per tree {#coding-loop/FR-628/S4}
- **GIVEN** a task run that already rebuilt for tree T
- **WHEN** a later check on T is red and all foreign
- **THEN** no second rebuild runs and `coding-loop/FR-629` decides the run

#### Scenario: a rebuild that fails {#coding-loop/FR-628/S5}
- **GIVEN** an all-foreign red and an offline dependency fetch that exits 1
- **WHEN** the runner rebuilds
- **THEN** the check is not run again and the run parks as a slot fault naming the rebuild's log

### Requirement: `coding-loop/FR-629` - a foreign red that stands after the rebuild parks on the base or on the slot

When an all-foreign red stands after the rebuild of `coding-loop/FR-628`, the runner SHALL read the verdict of the finish gate (`loop: [finish_gate:]`, default `prepush`) on the tree of the run's base commit from the verdict record (`testing/FR-1034`); with no verdict there it SHALL grade that tree in a scratch worktree as `coding-loop/FR-045` grades a head and write the verdict to the record, so the base tree is graded at most once per repository. When that verdict failed on a step of a standing foreign finding, the run SHALL park with cause `base` and the base commit, mark no slot, and the watch SHALL start the task again once the base moves past that commit. Otherwise the run SHALL park as a slot fault: cause `host`, class `env`, fault `slot <path>`, the worktree's slot marked unhealthy (`coding-loop/FR-630`) and the slot returned as `coding-loop/FR-587` returns a parked run's slot. The watch SHALL start a task parked on a slot fault again, in a slot that holds no mark, at most once per task and base commit; after a second slot fault it SHALL start it no more until a person or the orchestrator resumes it.

#### Scenario: the base is red {#coding-loop/FR-629/S1}
- **GIVEN** a standing foreign `source_rules` finding and a `prepush` verdict on the base tree that failed naming `source_rules`
- **WHEN** the runner decides the run
- **THEN** no scratch worktree is graded, the run parks with cause `base` naming the base commit, no slot is marked, and the watch starts the task again once the base head is a later commit

#### Scenario: the base is green {#coding-loop/FR-629/S2}
- **GIVEN** a standing foreign `gettext` finding and a `prepush` verdict `ok` on the base tree
- **WHEN** the runner decides the run
- **THEN** the run parks with cause `host`, class `env` and fault `slot <path>`, the slot is marked unhealthy, and the watch starts the task again in a slot that holds no mark

#### Scenario: no verdict on the base tree {#coding-loop/FR-629/S3}
- **GIVEN** two loops of one repository on base commit B whose tree has no `prepush` verdict, each with a standing foreign red
- **WHEN** both decide their runs
- **THEN** B's tree is graded once in a scratch worktree, the verdict is written to the record, and the second loop reads it

#### Scenario: a second slot fault {#coding-loop/FR-629/S4}
- **GIVEN** a task restarted in another slot after a slot fault on base commit B
- **WHEN** its run parks on a slot fault on B again
- **THEN** the watch does not start the task again, and the orchestrator item of the slot fault stays open

#### Scenario: neither park is the task's own {#coding-loop/FR-629/S5}
- **GIVEN** a stream whose window holds a park with cause `base` and a slot fault with cause `host`
- **WHEN** the watch reads the breaker window
- **THEN** neither park takes a place in the window

### Requirement: `coding-loop/FR-630` - an unhealthy slot is taken by no loop until it is recreated

A slot marked unhealthy SHALL hold, beside its owner file, a mark that names the reason, the time, the run and the log. No take SHALL return a marked slot. While a marked slot has no owner, the watch SHALL remove its worktree, dependencies and build, clear the mark and record a `slot_recreated` event, so the next take prepares the slot afresh. The watch SHALL keep one open item of kind `slot_fault` per marked slot, addressed to the orchestrator and naming the slot, the run, the fault and the log, and SHALL close it when the slot is recreated. `status` and `status --json` SHALL show each marked slot with its reason, run and age.

#### Scenario: a take skips a marked slot {#coding-loop/FR-630/S1}
- **GIVEN** a pool of two slots, slot 1 free and marked unhealthy and slot 2 free
- **WHEN** a loop takes a slot
- **THEN** it gets slot 2

#### Scenario: a free marked slot is recreated {#coding-loop/FR-630/S2}
- **GIVEN** slot 1 marked unhealthy with no owner and an open `slot_fault` item for it
- **WHEN** the watch ticks
- **THEN** slot 1 holds no worktree, dependencies or build, its mark is gone, a `slot_recreated` event is recorded, the item is closed, and the next take prepares slot 1

#### Scenario: a held marked slot waits {#coding-loop/FR-630/S3}
- **GIVEN** slot 1 marked unhealthy and still owned by a loop
- **WHEN** the watch ticks
- **THEN** slot 1 is not touched and its mark stays

#### Scenario: the status names the slot {#coding-loop/FR-630/S4}
- **GIVEN** slot 3 marked unhealthy 40 minutes ago by run R for fault `gettext: could not compile dependency :lagrange_kernel`
- **WHEN** a person runs `status` and `status --json`
- **THEN** the text names slot 3, the reason, R and 40 minutes, and the JSON holds the same under `unhealthy_slots`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-526` - a gate is not run again on a tree, base and environment that already hold its red

Each `gate_run` event (`coding-loop/FR-265`) SHALL also record the tree,
the base commit, the environment fingerprint (design D4 of the archived
`stop-spending-gates-on-reds-a-turn-cannot-move`), the outcome of
`coding-loop/FR-527` and, for a red, its findings with the foreign mark of
`coding-loop/FR-627`. Before it runs a gate
for a change, the runner SHALL look up the newest `gate_run` of that
change and gate on the same tree, base commit and fingerprint, and when it
is red, did not exit 75 and holds at least one own finding SHALL reuse its
verdict, recording a `check_reused` event that names the event it reused,
and run no gate. A red whose findings were all foreign SHALL NOT be
reused. A task start whose reused red is the one its task's last run
stalled on SHALL park with one ask naming that event's log instead of
starting a coder turn.

#### Scenario: the next task after a park reuses the red {#coding-loop/FR-526/S1}
- **GIVEN** task 1.1 parked after a red check on tree T, base B and fingerprint F
- **WHEN** task 1.2 starts on T, B and F
- **THEN** the gate command is not run, a `check_reused` event names 1.1's `gate_run` event, and 1.2's first prompt holds that check's findings

#### Scenario: a turn that made no edit {#coding-loop/FR-526/S2}
- **GIVEN** a red check on tree T and a coder turn after which the tree is still T
- **WHEN** the runner judges the turn
- **THEN** the gate command is not run again, and the task stalls as `the turn moved no line`

#### Scenario: a changed environment runs the gate {#coding-loop/FR-526/S3}
- **GIVEN** a red `gate_run` on T and B under fingerprint F, and a PATH that now resolves one more executable
- **WHEN** the task starts again on T and B
- **THEN** the fingerprint differs from F and the gate runs

#### Scenario: a capped run is not reused {#coding-loop/FR-526/S4}
- **GIVEN** a `gate_run` on T, B and F that exited 75
- **WHEN** a task starts on T, B and F
- **THEN** the gate runs

#### Scenario: a restart onto the red it stalled on {#coding-loop/FR-526/S5}
- **GIVEN** task 2.1 whose last run stalled on a red `gate_run` on T, B and F
- **WHEN** a new loop starts 2.1 on T, B and F
- **THEN** no gate and no coder turn run, and the task parks with one ask naming that `gate_run`'s log

#### Scenario: an all-foreign red is not reused {#coding-loop/FR-526/S6}
- **GIVEN** a red `gate_run` on T, B and F whose findings were all foreign
- **WHEN** a task starts on T, B and F
- **THEN** the gate runs
