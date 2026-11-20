## ADDED Requirements

### Requirement: `coding-loop/FR-155` - one lander per repository lands queued branches in order

`mix gatehouse.land enqueue BRANCH [--change CHANGE]`, or `mix
gatehouse.land enqueue` inside a lane, SHALL add an entry naming the
branch, its change, its head sha, the lane's path and the time to a queue
under the repository's common git directory (`git rev-parse
--git-common-dir`), so that every worktree of the repository reads one
queue; a branch already queued SHALL keep its place and get its head
updated. `mix gatehouse.land run` SHALL take the lander lock, a file in
the same place holding the lander's pid and process start time, created
only when absent; a lock whose pid is not alive or whose start time
differs SHALL be removed and taken. When a live lander holds the lock,
`run` SHALL print its pid and the queue's length and exit 0 at once. The
lander SHALL land the entries first in, first out, one at a time, by the
steps of `coding-loop/FR-032` and `lagrange-reviewer/references/landing.md`,
waiting for the heavy-run lock of `testing/FR-935` for the finish gate, until the queue is empty, and then release the lock. An
entry that lands SHALL leave the queue with its merge sha in the land
log; an entry whose step fails SHALL leave the queue as returned, with
the step and its first finding written to the lane's report
(`coding-loop/FR-153`). `mix gatehouse.land status` SHALL print the
lander, the queue in order and the last ten outcomes. The loop runner
SHALL land through the same queue.

#### Scenario: two orchestrators, one lander {#coding-loop/FR-155/S1}
- **GIVEN** a fixture repository with two lane worktrees, each green alone, and branches A and B enqueued in that order from different worktrees
- **WHEN** `mix gatehouse.land run` starts in one worktree and, while it lands A, `mix gatehouse.land run` starts in the other
- **THEN** the second exits 0 at once naming the first's pid, the base gains the merge of A and then the merge of B, and the queue is empty

#### Scenario: a dead lander's lock {#coding-loop/FR-155/S2}
- **GIVEN** a lock naming a pid that is not alive, and one queued entry
- **WHEN** `mix gatehouse.land run` runs
- **THEN** it takes the lock, lands the entry and removes the lock

#### Scenario: a reused pid {#coding-loop/FR-155/S3}
- **GIVEN** a lock naming the pid of a live process whose start time differs from the lock's
- **WHEN** `mix gatehouse.land run` runs
- **THEN** it treats the lock as stale and lands

#### Scenario: a returned entry {#coding-loop/FR-155/S4}
- **GIVEN** queued A whose trial merge fails one whole-tree check, and queued B after it
- **WHEN** the lander runs
- **THEN** A leaves the queue as returned, A's lane report names the step and the finding, the base does not gain A, and B lands

#### Scenario: enqueue twice {#coding-loop/FR-155/S5}
- **GIVEN** A and B queued, and A's lane commits once more
- **WHEN** `mix gatehouse.land enqueue` runs in A's lane
- **THEN** the queue holds A then B, and A's entry names the new head

#### Scenario: the runner uses it {#coding-loop/FR-155/S6}
- **GIVEN** the loop runner with a finished change and a lane entry queued before it
- **WHEN** the runner lands the change
- **THEN** the change's branch is enqueued after the lane's entry and lands after it

### Requirement: `coding-loop/FR-157` - a change whose tasks are all done is archived as it lands

Before it rebases an entry, the lander SHALL archive the entry's change
on the lane's branch by step 1 of the lane landing when every task in the
change's `tasks.md` is ticked on that branch and the change's
`blast_radius` is not `critical`, so that one merge carries the code and
the archive. A change with an open task SHALL land without an archive
and stay open. A `critical` change SHALL land without an archive and be
listed by `mix gatehouse.land status` as waiting for accept. `mix
gatehouse.land --archive-done [--dry-run]` SHALL archive, on the base
through the queue, each open change whose tasks are all ticked on the
base, whose review record holds a landed verdict and, for `critical`, the
person's accept (`coding-loop/FR-043`), and with `--dry-run` only list
them. An archive that `openspec archive` refuses SHALL return the entry
with the refusal as its finding.

#### Scenario: the last task lands with its archive {#coding-loop/FR-157/S1}
- **GIVEN** a queued lane of a `coupled` change whose tasks are all ticked
- **WHEN** the lander lands it
- **THEN** the merge's tree holds the change under `openspec/changes/archive/` and its delta in the living spec, and the change is no longer open

#### Scenario: an open task {#coding-loop/FR-157/S2}
- **GIVEN** a queued lane of a change with one task unticked
- **WHEN** the lander lands it
- **THEN** the merge holds the lane's code and the change is still open

#### Scenario: critical waits {#coding-loop/FR-157/S3}
- **GIVEN** a queued lane of a `critical` change whose tasks are all ticked
- **WHEN** the lander lands it, and then `mix gatehouse.land --archive-done` runs before and after the person's accept is recorded
- **THEN** the merge holds no archive, the first sweep archives nothing, and the second archives the change

#### Scenario: a refused archive {#coding-loop/FR-157/S4}
- **GIVEN** a queued lane whose change's delta modifies a requirement the living spec lacks
- **WHEN** the lander lands it
- **THEN** the entry is returned with `openspec archive`'s refusal, and the base is unchanged

#### Scenario: the sweep's dry run {#coding-loop/FR-157/S5}
- **GIVEN** two open changes with all tasks ticked on the base and landed review records, and one with an open task
- **WHEN** `mix gatehouse.land --archive-done --dry-run` runs
- **THEN** it lists the two and changes nothing

### Requirement: `coding-loop/FR-535` - the landing command is a package task on the one landing queue

`mix lagrange.land` SHALL be a task of the `lagrange_loop` package, and the landing, plan and batch behaviour it runs (`coding-loop/FR-249`, `coding-loop/FR-251`, `coding-loop/FR-255`, `coding-loop/FR-266`, `coding-loop/FR-357`, `coding-loop/FR-359`) SHALL live in that package with no copy in a product's own tree. Each invocation SHALL enqueue its branches on the repository's one landing queue (`coding-loop/FR-155`) and merge only while it holds the lander lock, so it and `mix gatehouse.land run` never land at once. Its gate run SHALL take its seat through the heavy-run admission of `testing/FR-935`, as the queue's lander does. Steps a product runs in the landing tree before the gate SHALL come from the `before_gate:` commands of the `land:` settings section, run in order, the first failing one stopping the landing with that command as the fix.

#### Scenario: a product with no landing code of its own {#coding-loop/FR-535/S1}
- **GIVEN** a fixture product that depends on `lagrange_loop`, has no `ops/` directory, and two lane branches
- **WHEN** it runs `mix lagrange.land lane/one lane/two --plan`
- **THEN** the command prints one batch holding both branches, and `mix help lagrange.land` names a module of `lagrange_loop`

#### Scenario: two landing commands, one lander {#coding-loop/FR-535/S2}
- **GIVEN** `mix gatehouse.land run` landing branch A and holding the lander lock
- **WHEN** `mix lagrange.land lane/b` starts
- **THEN** B's entry is queued after A, the base's merges are A's and then B's, and no two finish gates overlap

#### Scenario: a product's step before the gate {#coding-loop/FR-535/S3}
- **GIVEN** a `land:` section with `before_gate: ["mix lagrange.loop rehearse --stale"]`, and a second product with no `land:` section
- **WHEN** each lands one branch
- **THEN** the first runs the rehearsal once in the landing tree before its gate, and the second runs no step before its gate

### Requirement: `coding-loop/FR-536` - a landing merges only what the authorship predicate passes

Before it merges a branch, the lander SHALL ask the authorship predicate (`verification/FR-1310`) about each path the `readonly:` setting protects that the branch changes against the landing tree, and SHALL return the entry, naming the path and the commit, when the predicate answers yes. The lander's merges SHALL run as the bound actor (`verification/FR-1312`) and set no actor of their own, so the `readonly` step in the landing tree judges them as it judges any merge. The lander SHALL NOT resolve a conflict on a protected path, and such a conflict SHALL stop that branch's landing, naming the path and a person's terminal as the repair.

#### Scenario: a lane carrying approvals {#coding-loop/FR-536/S1}
- **GIVEN** a lane whose only change to protected paths is an approval commit of change C
- **WHEN** the lander lands it
- **THEN** the merge is on the base and the `readonly` step in the landing tree passes

#### Scenario: an agent's edit of a contract {#coding-loop/FR-536/S2}
- **GIVEN** queued lanes A and B, where A holds an agent's commit X that edits `openspec/changes/c/contract.yaml`, which `readonly:` protects
- **WHEN** the lander runs
- **THEN** A is returned naming the path and X, nothing of A is on the base, and B lands

#### Scenario: published base commits {#coding-loop/FR-536/S3}
- **GIVEN** a landing tree, and the base's upstream gaining a commit that edits a protected spec
- **WHEN** the lander merges the upstream into the tree
- **THEN** the merge passes the predicate and the gate, and the landing goes on

#### Scenario: a conflict on a protected path {#coding-loop/FR-536/S4}
- **GIVEN** two queued lanes that change `openspec/changes/c/.openspec.yaml` in conflicting ways
- **WHEN** the lander lands the second after the first
- **THEN** the second is returned naming the path and a person's terminal, and the lander made no merge commit for it

### Requirement: `coding-loop/FR-537` - a shipped skill names only a command a package defines

Every `mix` task a skill shipped in the plugin names, and every `mix` task a package's module runs as a command, SHALL be a task one of the packages defines. The plugin's test suite SHALL fail, naming the file, the line and the task, for any other. The landing lines of the shipped skills SHALL name `mix lagrange.land` for a landing up to the push and `mix gatehouse.land enqueue` for handing a lane to the queue.

#### Scenario: a task only one product has {#coding-loop/FR-537/S1}
- **GIVEN** a shipped skill whose line 12 names `mix acme.deploy`, which no package defines
- **WHEN** the plugin's test suite runs
- **THEN** it fails naming the skill's file, line 12 and `mix acme.deploy`

#### Scenario: a packaged module's command {#coding-loop/FR-537/S2}
- **GIVEN** a package module that runs `mix lagrange.land --batch` as a command
- **WHEN** the plugin's test suite runs
- **THEN** it passes the module, since `lagrange_loop` defines the task

#### Scenario: the landing skills {#coding-loop/FR-537/S3}
- **GIVEN** the shipped skills `lagrange-lane-protocol`, `lagrange-orchestrator` and `lagrange-reviewer`
- **WHEN** the plugin's test suite reads them
- **THEN** each landing line names `mix lagrange.land` or `mix gatehouse.land enqueue`, and none names a path under `ops/`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-249` - one command lands branches up to the push

`mix lagrange.land BRANCH... [--name NAME]` SHALL fetch REMOTE, the
remote the base's upstream names, refuse before creating anything a
BRANCH that does not resolve, and make the worktree `land/NAME` from
REMOTE/BASE at `<repo>-wt/land-NAME` through the lane worktree command
of `testing/FR-1109`, so it starts from the invoking checkout's build.
NAME defaults to the first BRANCH's last path segment. In that tree it
SHALL run `git merge --no-edit` for each BRANCH in order, then `mix
precommit`, then `mix openspec.check`, each as the bound actor
(`verification/FR-1312`), then fetch REMOTE and check that REMOTE/BASE
is an ancestor of the tree's head. When every step passes it SHALL print
the push command for that tree and push nothing. The first failing step
SHALL stop it with the step, the tree and the fix. Run again with the
same NAME, it SHALL reuse the tree on `land/NAME`, so a fix made there
continues the landing.

#### Scenario: a green landing prints the push {#coding-loop/FR-249/S1}
- **WHEN** `mix lagrange.land lane/one lane/two` runs and every step passes
- **THEN** `land/one` holds both branches, `mix precommit` and `mix openspec.check` ran there in that order as the bound actor, the output names `git -C <tree> push REMOTE HEAD:BASE`, and REMOTE's BASE is unchanged

#### Scenario: a red gate stops the landing {#coding-loop/FR-249/S2}
- **WHEN** `mix precommit` fails in the tree
- **THEN** the command fails naming `mix precommit`, the tree and the fix, `mix openspec.check` does not run, and the same command run again after the fix reuses the tree and passes

#### Scenario: origin/main moved during the gates {#coding-loop/FR-249/S3}
- **WHEN** REMOTE's BASE gains a commit the tree lacks while the gates run
- **THEN** the command fails naming the merge of REMOTE/BASE into the tree as the fix, and prints no push

#### Scenario: an unknown branch or a conflict {#coding-loop/FR-249/S4}
- **WHEN** a BRANCH does not resolve, or a BRANCH conflicts with the ones merged before it
- **THEN** an unknown BRANCH fails before any tree is created, and a conflict fails naming the branch and the commit that concludes the merge, before any gate runs

#### Scenario: the base's own remote {#coding-loop/FR-249/S5}
- **GIVEN** a base `main` whose upstream is `server/main`, and an `origin` remote whose `main` is behind it
- **WHEN** `mix lagrange.land lane/one` runs
- **THEN** the tree starts from `server/main`, the printed push names `server`, and `origin` is neither fetched nor named

### Requirement: `coding-loop/FR-251` - landing merges a moved main before and after the gates

`mix lagrange.land` SHALL fetch REMOTE (`coding-loop/FR-249`) and merge
REMOTE/BASE into the landing tree after the branches and before the
first gate. When REMOTE/BASE has moved once the gates pass, it SHALL
merge it again and rerun both gates on the new tree, for at most two
gate rounds, and then stop with the merge of REMOTE/BASE as the fix. A
merge of REMOTE/BASE that conflicts SHALL be aborted and SHALL stop the
command with the conflicting paths and the fix before any gate runs. It
SHALL print the push command only when REMOTE/BASE is an ancestor of the
tree after the last round, and push nothing.

#### Scenario: main moved before the gates {#coding-loop/FR-251/S1}
- **WHEN** REMOTE's BASE gains a commit before `mix lagrange.land` runs
- **THEN** the land tree holds that commit, each gate ran once, and the push command is printed

#### Scenario: main moved during the gates {#coding-loop/FR-251/S2}
- **WHEN** REMOTE's BASE gains a commit while the gates run and it merges cleanly
- **THEN** the tree holds that commit, both gates ran a second time there, and the push command is printed

#### Scenario: main keeps moving {#coding-loop/FR-251/S3}
- **WHEN** REMOTE's BASE gains a commit during each of two gate rounds
- **THEN** the command fails naming the merge of REMOTE/BASE into the tree as the fix, and prints no push

#### Scenario: main conflicts with the tree {#coding-loop/FR-251/S4}
- **WHEN** REMOTE/BASE conflicts with the tree
- **THEN** the merge is aborted, the command fails naming the conflicting paths, and no gate runs
