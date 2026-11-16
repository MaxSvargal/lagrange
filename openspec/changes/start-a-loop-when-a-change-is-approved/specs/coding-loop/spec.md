## ADDED Requirements

### Requirement: `coding-loop/FR-015` — the watch starts an approved change once its dependencies are met

`mix lagrange.loop watch` SHALL, at a configured interval, fetch the
product's base and start one loop for each change whose metadata on the
base reads approved, read through the product's dialect
(`verification/FR-999`), that is planned as `verification/FR-1011` reads
it, whose every `depends_on` is met on the base (`verification/FR-1293`),
and that has no
live or finished loop. Blast radius SHALL NOT decide
whether the watch starts a change. Each start SHALL be a run event naming
the commit it was read from.

#### Scenario: dependencies archived {#coding-loop/FR-015/S1}
- **GIVEN** the base holds approved change C depending on B, and B is archived
- **WHEN** the watch reads the base twice
- **THEN** one loop runs C, and its first event names the base's commit

#### Scenario: a dependency still open {#coding-loop/FR-015/S2}
- **GIVEN** approved change C depending on B, and B is approved but not archived
- **WHEN** the watch reads the base
- **THEN** it starts B and not C, and `status` lists C as waiting on B

#### Scenario: a critical change {#coding-loop/FR-015/S3}
- **WHEN** the base holds a change with `status: approved` and `blast_radius: critical` and no open dependency
- **THEN** the watch starts its loop

### Requirement: `coding-loop/FR-016` — locks from the contracts bound what runs side by side

The watch SHALL hold, for each live loop, the locks its change implies
(`verification/FR-1025`): an exclusive lock on each resource whose shape
the change changes, and the repository's one migration lock when its
contract lists any resource as `added`, `modified` or `removed`. A
landing whose diff touches a path under `loop: [migration_paths:]`
(default `priv/repo/migrations` and `priv/resource_snapshots`) SHALL take
the migration lock before its rebase (`coding-loop/FR-032`), waiting
while another live loop holds it. It SHALL start no change whose locks
conflict with those held, start a change with `exclusive: true` only
when no loop is live, and start nothing while such a change's loop is
live. `stream:` SHALL NOT bound starts. Among startable changes it SHALL
start them in the order of `coding-loop/FR-492`: priority as that
requirement reads it, lowest first and unset last, then the number of
changes waiting on each, most first, then change id. `status` SHALL name the reason each approved change
waits, naming the lock and the loop that holds it. The watch SHALL start
nothing while it is paused or past the machine's limits
(`coding-loop/FR-011`, `coding-loop/FR-012`). The finish of a change that
held a shape lock SHALL also run the commands `loop: [finish: [shape:]]`
names.

#### Scenario: one shape at a time {#coding-loop/FR-016/S1}
- **GIVEN** approved changes C and D whose contracts both add an attribute to the existing `App.Stock.Item`, with no open dependency
- **WHEN** the watch reads the base
- **THEN** it starts C, and `status` lists D as waiting on the shape lock of `App.Stock.Item` held by C's loop

#### Scenario: an exclusive change {#coding-loop/FR-016/S2}
- **GIVEN** a live loop of change C and an approved change E with `exclusive: true`
- **WHEN** the watch reads the base
- **THEN** E waits until C's loop ends, and while E runs nothing else starts

#### Scenario: a paused machine {#coding-loop/FR-016/S3}
- **GIVEN** `pause --all` in effect
- **WHEN** an approved change becomes startable
- **THEN** the watch starts its loop only after `resume --all`

#### Scenario: two changes that both migrate {#coding-loop/FR-016/S7}
- **GIVEN** approved changes C and D with no open dependency, whose contracts add `App.Stock.Lot` and `App.Ledger.Entry`
- **WHEN** the watch reads the base
- **THEN** it starts C, and `status` lists D as waiting on the migration lock held by C's loop

#### Scenario: priority before number {#coding-loop/FR-016/S8}
- **GIVEN** startable changes 12 with `priority: 2` and 30 with `priority: 1`, whose locks conflict
- **WHEN** the watch reads the base
- **THEN** it starts 30, and 12 waits on 30's lock

#### Scenario: plain reads and streams {#coding-loop/FR-016/S5}
- **GIVEN** two approved `contained` changes in `stream: stock` whose contracts both list `App.Stock.Item` under `resources:` with neither `modified` nor `removed`
- **WHEN** the watch reads the base
- **THEN** both start

#### Scenario: a finish for a shape change {#coding-loop/FR-016/S6}
- **GIVEN** `finish: [shape: ["mix test test/reconciliation"]]` and a change that held a shape lock
- **WHEN** its finish runs
- **THEN** the command runs before the archive, and a change that held no shape lock does not run it

### Requirement: `coding-loop/FR-017` — the loop plans a draft and brings the plan to the base

The watch SHALL start one plan run for a change on the base that holds
a proposal and specs, is not planned (`verification/FR-1011`), and reads
approved under `loop: [plan_approval: :auto]` (`coding-loop/FR-027`) or
draft under `:human`, and for any open change that reads `plan: ready`.
The plan run SHALL run the planner: the model `loop: [models:
[planner:]]` pins for the change's radius (`coding-loop/FR-022`), with
the coder's prompt prefix, tools, settings, budget and overflow rules
(`coding-loop/FR-002`, `coding-loop/FR-052`, `coding-loop/FR-053`), on a
branch `plan/<change>/<run>`, whose task is the plan. A change SHALL
have one planner session: a later plan run of the change SHALL resume it
while its peak context is below `soft_share` of `session_tokens`, and
SHALL otherwise start a fresh session whose first prompt holds the last
plan run's closing note. Its first prompt SHALL invoke the product's planning
skill with the change: `loop: [skills: [plan:]]` (default
`openspec-propose`) when the change holds no `design.md` or `tasks.md`,
and `loop: [skills: [replan:]]` (default `openspec-update-change`) when
it holds them, falling back to the built-in prompt as `coding-loop/FR-002`
does. Its check SHALL run `openspec validate --strict` and the product's
process gate, and SHALL fail on any change outside the change's
`design.md`, `tasks.md` and proposed contract (`openspec:
[proposed_contract:]`), a write to `contract.yaml` or to the change's
metadata included, so a planner never sets a status, `priority:`,
`depends_on` or `exclusive:`. The plan SHALL give each open task that
waits on no one a `{tokens: N}` estimate of the context its coder adds
to a session (`coding-loop/FR-052`), and the check SHALL fail naming
each such task with no estimate or with one above `loop: [task_share:]`
(default 0.25) of `session_tokens`. A failed check SHALL go back to
the same session as a repair (`coding-loop/FR-004`). A passed plan SHALL
land on the base (`coding-loop/FR-032`) without an archive, with
`plan: ready` removed and the status `coding-loop/FR-027` decides; when
the change stays approved, the same commit SHALL move its proposed
contract by the approve step of `verification/FR-1008`, recording the
person whose approval it carries and the rule. `mix lagrange.loop plan
CHANGE --note TEXT` SHALL start a plan run whose coder receives the
note, or queue the note while a loop runs the change
(`coding-loop/FR-042`).

#### Scenario: a draft without tasks {#coding-loop/FR-017/S1}
- **GIVEN** `plan_approval: :human`, and the base holds draft C with a proposal and specs and no `tasks.md`
- **WHEN** the watch reads the base
- **THEN** one plan run starts for C, and after it passes the base holds C's `design.md`, `tasks.md` and contract with C still a draft

#### Scenario: a planner edits a spec {#coding-loop/FR-017/S2}
- **WHEN** a plan run's diff changes a file under the change's `specs/`
- **THEN** the check fails naming that file, and the repair resumes the same session

#### Scenario: a planned draft {#coding-loop/FR-017/S3}
- **WHEN** the base holds a planned draft C
- **THEN** the watch starts no plan run for C

#### Scenario: the product's planning skill {#coding-loop/FR-017/S4}
- **GIVEN** a worktree holding `.claude/skills/openspec-propose/SKILL.md`, and approved change C with a proposal and specs and no `design.md`
- **WHEN** C's plan run starts
- **THEN** its first prompt invokes `openspec-propose` with C, and a later plan run for C after `plan: ready` invokes `openspec-update-change`

#### Scenario: an unplanned draft under auto {#coding-loop/FR-017/S5}
- **GIVEN** the default `plan_approval`, and draft C with a proposal and specs and no `tasks.md`
- **WHEN** the watch reads the base
- **THEN** no plan run starts for C until a person approves it

#### Scenario: tasks sized to the budget {#coding-loop/FR-017/S6}
- **GIVEN** `session_tokens: 220000` and the default `task_share`
- **WHEN** a plan run's `tasks.md` marks task 1.2 `{tokens: 70000}` and gives task 1.3 no estimate
- **THEN** the check fails naming 1.2 with 70000 against 55000 and 1.3 as unestimated, and the repair resumes the same planner session

#### Scenario: a replan resumes the planner {#coding-loop/FR-017/S7}
- **GIVEN** change C planned by planner session P whose peak context is 60000, and `session_tokens: 220000`
- **WHEN** `plan C --note TEXT` starts a plan run
- **THEN** the run resumes P on the `planner:` model with the note, and no new planner session starts

### Requirement: `coding-loop/FR-018` — an agent never approves, and the loop starts what was approved

The loop SHALL NOT change a change's status to approved. Its MCP server
SHALL offer an `approve` tool that runs `mix gatehouse.openspec.approve`
with the names given and `--commit`, for the chat that drives the loop:
with `--by orchestrator` when the orchestrator approves on its own, and
without it when the person named the changes. No agent session SHALL
write a change's `contract.yaml`.
Every agent session the loop starts SHALL run with `GATEHOUSE_ACTOR=agent`
and without the loop's MCP server, and every commit the loop makes
itself SHALL be made with `GATEHOUSE_ACTOR=runner`. The watch SHALL start
an approved change on its next read of the base after the approval
reaches it.

#### Scenario: approved from a chat {#coding-loop/FR-018/S1}
- **GIVEN** three planned drafts on the base with no open dependency among them
- **WHEN** a person's chat calls `approve` with the three
- **THEN** the base gains one approval commit, and the next watch starts the loops the locks and limits allow

#### Scenario: a plan run tries to approve {#coding-loop/FR-018/S2}
- **WHEN** a scripted coder in a plan run writes `status: approved` in its change's metadata
- **THEN** the plan's check fails naming the status line, and nothing reaches the base

### Requirement: `coding-loop/FR-027` - a plan lands with no second approval when the person's rule says so

`loop: [plan_approval:]` SHALL take `:auto` (the default) or `:human`. A
person approves a change's proposal and specs (`verification/FR-1008`);
under `:auto` that approval SHALL carry to the plan the loop writes, and
under `:human` a person approves the plan too. Under `:auto`, after a
plan run's check passes, a reviewer run (`coding-loop/FR-019`: read-only
tools, the `reviewer:` model of the change's radius, which
`coding-loop/FR-022` keeps apart from the planner's) SHALL judge the change's
proposal, specs and plan together. The runner SHALL land the plan with
the status approved only when all of these hold: the verdict is `pass`
with no finding; no change request was filed during the run
(`coding-loop/FR-035`); the plan changes nothing under the change's
`specs/`; and the contract lists no resource and no scenario app that
the proposal and specs do not name, and takes no shape lock
(`verification/FR-1025`) on a change whose `blast_radius` is
`contained`. The runner SHALL make that landing commit with
`GATEHOUSE_ACTOR=runner` through the library entry point of
`verification/FR-1008` (`Gatehouse.OpenSpec.Approve.approve/3` with
`by: {:rule, "loop.plan_approval=auto"}` and `person:` naming the
person whose approval the plan carries), never through the approve
command, which refuses a runner. Its trailers SHALL read
`Approved-By: runner`, `Approval-Rule: loop.plan_approval=auto` and
`Person:`, and SHALL also name the last commit that changed
`.gatehouse.exs` and its author, the person's approval commit, and the
reviewer's session and model. When any of these fails, the
runner SHALL land the plan with the status draft and one inbox question
(`coding-loop/FR-037`) naming the reason: the finding, the change
request, the spec path or the contract entry the proposal does not
name. Under `:human` no reviewer run SHALL judge the plan, and the plan
SHALL land with the status draft.

#### Scenario: a plan lands approved {#coding-loop/FR-027/S1}
- **GIVEN** the default `plan_approval`, approved change C with a proposal and specs, and a scripted planner whose plan passes the check and whose contract names only resources C's proposal names
- **WHEN** the reviewer passes with no finding
- **THEN** the base gains one runner commit holding C's plan with C still approved, its trailers name `loop.plan_approval=auto`, the commit that last changed `.gatehouse.exs`, C's approval commit and the reviewer's session, and the next watch starts C

#### Scenario: a reviewer finding {#coding-loop/FR-027/S2}
- **GIVEN** the setup of S1
- **WHEN** the reviewer's verdict holds one finding
- **THEN** C's plan lands with `status: draft`, the inbox holds one question naming the finding, and no loop starts C

#### Scenario: a wider contract {#coding-loop/FR-027/S3}
- **GIVEN** the setup of S1, and a contained change whose plan's contract modifies a resource its proposal does not name
- **WHEN** the reviewer passes
- **THEN** C's plan lands with `status: draft`, and the inbox question names the resource

#### Scenario: plans under human approval {#coding-loop/FR-027/S4}
- **GIVEN** `plan_approval: :human`, and draft C with a proposal and specs
- **WHEN** C's plan run passes its check
- **THEN** no reviewer run starts, and C's plan lands with `status: draft`

#### Scenario: the runner lands through the library, not the command {#coding-loop/FR-027/S5}
- **GIVEN** the setup of S1, `proposed_contract: "proposed/contract.yaml"`, and C's planner writing its contract there
- **WHEN** the reviewer passes with no finding
- **THEN** the landing commit moves C's proposed contract to `contract.yaml`, its trailers read `Approved-By: runner`, `Approval-Rule: loop.plan_approval=auto` and `Person:` naming C's approver, and the approve command run with `GATEHOUSE_ACTOR=runner` in the same checkout is refused and changes nothing

### Requirement: `coding-loop/FR-042` - an update to a running change waits for the next task boundary

While a loop runs a change, the loop SHALL queue updates to it in
arrival order: a base commit that edits the change's `proposal.md` or
`specs/`, and a note from `mix lagrange.loop plan CHANGE --note TEXT` or
the MCP tool `plan`, and a replan note the runner writes when a task
parks with the reason `overflow` or for an undecided outcome
(`coding-loop/FR-053`), naming the task, its partial closing notes, its
kept ref, its subtask commits and the rest's estimate. Queued updates
SHALL be applied together when the current task closes or parks, before
the next task starts. Applying them
SHALL bring the change's proposal and specs from the base onto the run's
branch in one runner commit, then run one plan run on that branch whose
first prompt invokes the replan skill (`coding-loop/FR-017`) with every
queued note. A conflict between the base's files and the branch SHALL
park the change with an ask naming the files. A ticked task SHALL stay
ticked unless a scenario id it names changed or was removed, in which
case it SHALL reopen. For an overflowed task the replan SHALL either
split its rest into tasks that each fit `task_share`, leaving its
committed subtasks ticked, or keep it whole with `{continue: REASON}` or
`{rewrite: REASON}` on its line, and the runner SHALL then run the
outcome that line names (`coding-loop/FR-053`). The runner SHALL record what the update changed
(tasks added, reopened and removed, scenarios changed) as a run event
and send it through `on_wait`. Under `plan_approval: :auto` the revised
plan SHALL pass `coding-loop/FR-027` before the loop goes on; otherwise
the change waits for a person. An update to an archived change SHALL be
written as a new draft change by the writer of `coding-loop/FR-041`,
naming the archived change as its origin.

#### Scenario: notes during a task {#coding-loop/FR-042/S1}
- **GIVEN** a loop running task 2.1 of change C
- **WHEN** two notes arrive through `plan C --note` before 2.1 closes
- **THEN** 2.1 runs to its end unchanged, then one plan run receives both notes in arrival order, and task 2.2 starts after it

#### Scenario: a changed scenario reopens its task {#coding-loop/FR-042/S2}
- **GIVEN** change C with ticked task 1.2 naming `FR-001/S2`, and a base commit that rewrites `FR-001/S2` in C's specs
- **WHEN** the next task boundary applies the update
- **THEN** task 1.2 is open again, the other ticked tasks stay ticked, and `on_wait` receives the list of what changed

#### Scenario: an update to an archived change {#coding-loop/FR-042/S3}
- **WHEN** a person sends a note through `plan C --note` for archived change C
- **THEN** the base gains a new draft whose proposal names C as its origin and holds the note, and C's archive is unchanged

#### Scenario: an overflow becomes a split {#coding-loop/FR-042/S4}
- **GIVEN** task 2.1 of change C parked with the reason `overflow`, a partial note estimating the rest at 250000 tokens, and subtask 2.1.1 committed
- **WHEN** the task boundary applies the update
- **THEN** one plan run receives the runner's note naming 2.1, the partial note and the kept ref, the revised `tasks.md` replaces 2.1's rest with tasks whose estimates are within the share, 2.1.1 stays ticked, and the next task starts after the plan passes `coding-loop/FR-027`

#### Scenario: the planner chooses a rewrite {#coding-loop/FR-042/S5}
- **GIVEN** overflowed task 2.1 whose outcome neither default decided
- **WHEN** the replan marks 2.1 `{rewrite: "the lot model is wrong"}` and the plan reviewer passes
- **THEN** the runner reverts 2.1's subtask commits, the run's ref still holds the kept diff, and 2.1 starts in a new session whose prompt holds the partial notes and the reason

### Requirement: `coding-loop/FR-025` — when nothing can start, the loop reports once

When the watch finds nothing to start or plan and no loop is live, it
SHALL build once per base commit a digest holding what `status`'s inbox
holds (`coding-loop/FR-037`): each open ask and change request with its
reason and evidence, planned drafts waiting for approval, and approved
changes that wait with the reason, each with its addressee
(`coding-loop/FR-054`). It SHALL queue the digest as a notice for the
orchestrator, and SHALL run `on_wait` with the digest's items for the
person and the count of its items for the orchestrator when either is
not zero.

#### Scenario: an empty queue {#coding-loop/FR-025/S1}
- **GIVEN** a planned `critical` draft and a planned `contained` draft waiting for approval, one open ask of a parked task, and nothing startable
- **WHEN** the watch reads the same base three times
- **THEN** `on_wait` ran once with the `critical` draft and a count of two items for the orchestrator, and the orchestrator's inbox holds one digest notice

#### Scenario: a new base commit {#coding-loop/FR-025/S2}
- **GIVEN** the digest was sent for commit A
- **WHEN** the base moves to commit B and nothing becomes startable
- **THEN** `on_wait` runs once more with the digest for B

### Requirement: `coding-loop/FR-038` — small changes in one package run as a line

The watch MAY start several startable changes as one line when their
contracts' scenarios name the same set of apps, their locks do not
conflict, and their open tasks number at most `loop: [line_tasks:]`
(default 12) in total. A change whose open dependencies are all earlier
changes of the line MAY join it. A line SHALL run its changes one after
another, each dependency before its dependents and otherwise in
change-id order, in one worktree with one `deps` and `_build`, switching
the worktree to each change's own branch. A dependent change's branch
SHALL be cut from its dependency's branch, and SHALL land after it. Each
change SHALL keep its own tasks, review and finish gate, and SHALL land
on its own (`coding-loop/FR-032`), while one coder session MAY run tasks
of several of the line's changes as a batch (`coding-loop/FR-051`). When a
task of a line parks, only its change and that change's dependents in
the line SHALL wait; the line SHALL go on with its next change.

#### Scenario: two small changes as a line {#coding-loop/FR-038/S1}
- **GIVEN** approved changes C and D with no dependency between them, whose contracts' scenarios all name `app: stock`, no lock conflict, 3 and 4 open tasks, and `line_tasks: 12`
- **WHEN** the watch reads the base
- **THEN** one worktree runs C's tasks and then D's, `deps` and `_build` are made once, C's and D's tasks run on their own branches, and each lands after its own finish gate

#### Scenario: a dependent pair {#coding-loop/FR-038/S2}
- **GIVEN** approved change D depending on approved change C, both small and in one package
- **WHEN** the line runs
- **THEN** C's tasks run first, D's branch starts from C's branch, and D lands after C

#### Scenario: a park holds only its dependents {#coding-loop/FR-038/S3}
- **GIVEN** a line of C, D depending on C, and E
- **WHEN** a task of C parks
- **THEN** D waits, E's tasks run in the line's worktree, and E lands

### Requirement: `coding-loop/FR-039` — the loop shows the roadmap

`mix lagrange.loop roadmap` and the loop's MCP tool `roadmap` SHALL
print what `mix gatehouse.openspec.roadmap --json` prints in the
product's root, unchanged, and change nothing.

#### Scenario: the roadmap from a chat {#coding-loop/FR-039/S1}
- **WHEN** a person's chat calls `roadmap`
- **THEN** it returns the same JSON as `mix gatehouse.openspec.roadmap --json`, and the tree is unchanged

### Requirement: `coding-loop/FR-055` — the orchestrator sets the order of startable changes

`mix lagrange.loop priority CHANGE N` and the loop's MCP tool `priority`
SHALL write `priority: N` in the change's metadata on the base, or
remove it when N is `none`, through the product's dialect
(`verification/FR-1024`), in one commit that changes nothing else, made
the way the `approve` tool's commit is (`coding-loop/FR-018`), with a
trailer `Priority-Set-By:` naming `orchestrator` under `--by
orchestrator` and `person` otherwise. It SHALL refuse an archived change
and `GATEHOUSE_ACTOR` set to `agent` or `runner`. The commit SHALL go
through the product's commit hooks, never skipping them, and SHALL pass
the metadata checks they run (the status check of
`verification/FR-1009` and the `readonly` step of
`verification/FR-1003`), since it changes only the `priority:` line; when
a hook refuses it, the command SHALL report the hook's finding and leave
the base and the working tree unchanged. The watch SHALL order
starts by the new value from its next read of the base
(`coding-loop/FR-016`).

#### Scenario: the orchestrator reorders {#coding-loop/FR-055/S1}
- **GIVEN** startable changes 12 and 30 with no `priority:`, whose locks conflict
- **WHEN** the chat calls `priority 30 1 --by orchestrator`
- **THEN** the base gains one commit changing only 30's metadata with the trailer `Priority-Set-By: orchestrator`, and the next watch starts 30 while 12 waits on 30's lock

#### Scenario: an agent cannot reorder {#coding-loop/FR-055/S2}
- **WHEN** `priority 30 1` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it is refused, and the base is unchanged

#### Scenario: the priority commit passes the commit hooks {#coding-loop/FR-055/S3}
- **GIVEN** a fixture checkout with the product's commit hooks installed, its status check and `readonly` step on, and a `readonly:` glob that also covers change metadata
- **WHEN** `priority 30 1 --by orchestrator` runs once with the default globs and once with that glob
- **THEN** the first lands one commit that the hooks passed; the second is refused naming the `readonly` step's finding, and the base and working tree are unchanged

### Requirement: `coding-loop/FR-040` - the reviewer decides every risk a closing note names

Each coder session's closing note (`coding-loop/FR-033`) SHALL list each
risk, deferral or open problem it leaves as an item with an id, its text
and, when it has one, its evidence. The reviewer's prompt
(`coding-loop/FR-019`) SHALL hold the items of every closing note of the
change as claims to judge, beside the diff the reviewer reads itself. Its
verdict SHALL decide each item as `fix`, `follow_up` or `dismiss`, each
with evidence: a file and line, a scenario id or a test. A verdict that
leaves an item undecided SHALL count as `unknown`. An item is inside the
change's contract when its evidence names a scenario id in the change's
contract or a file the change's diff changes. A `fix` item, and a
`follow_up` item inside the contract whose decision states no reason,
SHALL be a blocking finding that goes to the repair run of
`coding-loop/FR-019`. An item whose fix would change the change's own
specification SHALL be filed as a change request (`coding-loop/FR-035`),
not decided as a follow-up. Each blocking finding SHALL name the note
item it answers, or none. Over the last 20 reviewed changes, `status`
SHALL show the share of blocking findings that named no note item, and
SHALL name the removal rule "closing notes miss what review finds" when
that share is over one half.

#### Scenario: fix now {#coding-loop/FR-040/S1}
- **GIVEN** a closing note whose item says a retry has no backoff, with evidence a line of a file the change's diff changes
- **WHEN** the reviewer decides the item `fix`
- **THEN** the verdict blocks, a repair run's coder receives the item's text and evidence as a finding, and no draft change is written

#### Scenario: a deferral inside the contract without a reason {#coding-loop/FR-040/S2}
- **GIVEN** a closing note item whose evidence names a scenario id in the change's contract
- **WHEN** the reviewer decides it `follow_up` and states no reason
- **THEN** the item goes to the repair run as a blocking finding, and no draft change is written

#### Scenario: an undecided item {#coding-loop/FR-040/S3}
- **GIVEN** a closing note with two items
- **WHEN** the reviewer's verdict decides one of them
- **THEN** the verdict counts as `unknown`, and a new reviewer session judges again

#### Scenario: a risk the note missed {#coding-loop/FR-040/S4}
- **GIVEN** 20 reviewed changes whose 30 blocking findings include 18 that named no note item
- **WHEN** a person runs `status`
- **THEN** it shows 18 of 30 findings missed by the closing notes, and names the removal rule "closing notes miss what review finds"

### Requirement: `coding-loop/FR-041` - a deferred risk becomes a draft on the base

When a change's reviewer passes with `follow_up` items, the runner SHALL
match each against the open drafts on the base before it writes
anything: the reviewer names the draft an item matches, if any, and a
draft whose proposal's `## Evidence` section names the same scenario id
or test always matches. In the archive commit (`coding-loop/FR-020`),
the runner SHALL append a matched item's text, evidence and origin change
to that draft's `## Evidence` section, and SHALL write one draft change
under `openspec/changes/` for each unmatched item: metadata with
`status: draft`, and a proposal whose Why names the item and its origin
change and whose `## Evidence` section holds its evidence. Spec text the
reviewer proposes SHALL be written only when it passes the deterministic
checks of `coding-loop/FR-035`; otherwise the draft holds the proposal
alone. The archive commit's body SHALL name each draft written or
extended. The run table SHALL record each follow-up draft with its
origin change, and `status`'s inbox (`coding-loop/FR-037`) SHALL list
each one still a draft on the base, with its origin and the path of its
evidence. The loop SHALL NOT approve a follow-up draft
(`coding-loop/FR-018`). When the follow-up drafts on the base number more
than `loop: [followups_max:]` (default 10), the watch SHALL start no
approved change that is not a follow-up draft, SHALL start plan runs
(`coding-loop/FR-017`) only for follow-up drafts, and the inbox SHALL
show the count and the limit.

#### Scenario: a follow-up {#coding-loop/FR-041/S1}
- **GIVEN** a reviewer's passing verdict with one `follow_up` item outside the contract, whose evidence is `packages/lagrange_engine/lib/lagrange/engine/x.ex:40`
- **WHEN** the change lands
- **THEN** the base holds a new draft change whose proposal's `## Evidence` names that file and line and the origin change, the archive commit's body names the draft, and `status`'s inbox lists it with its origin

#### Scenario: an item an open draft already holds {#coding-loop/FR-041/S2}
- **GIVEN** an open draft whose `## Evidence` names the test `test/lagrange/loop/watch_test.exs`
- **WHEN** a landing change's reviewer defers an item whose evidence names the same test
- **THEN** no new draft is written, and that draft's `## Evidence` gains the item and its origin change in the archive commit

#### Scenario: the backlog limit {#coding-loop/FR-041/S3}
- **GIVEN** `followups_max: 2`, three follow-up drafts on the base, an approved follow-up change and an approved change that is not a follow-up, neither with an open dependency
- **WHEN** the watch reads the base
- **THEN** it starts the follow-up change only, and the inbox shows three follow-up drafts against the limit of 2

#### Scenario: a follow-up is only a draft {#coding-loop/FR-041/S4}
- **GIVEN** a follow-up draft the runner wrote
- **WHEN** the watch reads the base twice
- **THEN** the draft's metadata still reads `status: draft`, and no loop runs its tasks

#### Scenario: proposed spec text that fails a check {#coding-loop/FR-041/S5}
- **GIVEN** a follow-up item whose proposed spec text reuses a requirement id the base already holds
- **WHEN** the runner writes the draft
- **THEN** the draft holds the proposal with the item's evidence and no `specs/` directory
