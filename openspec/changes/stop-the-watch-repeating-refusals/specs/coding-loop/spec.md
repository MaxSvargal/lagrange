## ADDED Requirements

### Requirement: `coding-loop/FR-312` - the watch backs off an identical refusal

The watch SHALL key each refused start (a loop ended `refused` with a
`refused_start` event) by its change, its kind (`code` or `plan`), the
tree of `openspec/changes/<change>/` at the loop's base commit, and the
shape of its reasons, with ids, commit shas and numbers aside as in
`coding-loop/FR-286`. Refusals in a row with one key are identical. While
the newest loop of a change and kind is refused, the watch SHALL NOT
start that change and kind again before its backoff has passed since that
refusal: 15 minutes after the first identical refusal, doubled after each
further one, at most 4 hours. A base move that leaves the change tree the
same SHALL NOT reset the backoff. A change tree that differs from the
key's, at the commit the watch reads, SHALL let the watch start the change
on that tick, and a refusal with another reason shape SHALL start a new
count. While it holds a change, the watch SHALL list it as waiting with a
reason naming the refused run, the first line of its reason, the count of
identical refusals and the time of the next start. From the second
identical refusal the watch SHALL keep one open inbox item for the
orchestrator per change and kind, naming the reason and the count, and
SHALL close it on the first start of that change and kind that is not
refused. A refused plan run SHALL be held by this requirement and not by
`coding-loop/FR-281`.

#### Scenario: a base move does not repeat a refusal {#coding-loop/FR-312/S1}
- **GIVEN** an approved, planned fixture change whose code loop was refused at base commit A with "fails openspec validate --strict: Unknown item", and a commit B on the base that touches another change only
- **WHEN** the watch ticks at B 5 minutes after the refusal
- **THEN** the `:start` seam is not called, no `Loop` row is created, and the change waits with a reason naming the refused run, "Unknown item", the count 1 and the time 15 minutes after the refusal

#### Scenario: the backoff doubles and is capped {#coding-loop/FR-312/S2}
- **GIVEN** a change refused with one key twice, the second refusal at time T
- **WHEN** the watch ticks at T plus 29 minutes, at T plus 31 minutes, and, after six more identical refusals, 3 hours 59 minutes and 4 hours 1 minute after the last
- **THEN** it starts the change at T plus 31 minutes and at 4 hours 1 minute, and at neither earlier tick

#### Scenario: a changed change or reason starts at once {#coding-loop/FR-312/S3}
- **GIVEN** a change held 1 minute after an identical refusal
- **WHEN** a commit that edits the change's `tasks.md` lands on the base and the watch ticks, and, in a second run, the next refusal of the change gives another reason
- **THEN** the first tick starts the change, and after the other reason the count reads 1 and the backoff 15 minutes

#### Scenario: a refused plan run is retried after its backoff {#coding-loop/FR-312/S4}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run was refused, with the change text unchanged since
- **WHEN** the watch ticks 10 minutes and 16 minutes after the refusal
- **THEN** the first tick plans nothing and lists no `coding-loop/FR-281` reason for the change, and the second tick starts a plan run of it

#### Scenario: the orchestrator hears of a repeated refusal once {#coding-loop/FR-312/S5}
- **GIVEN** a change refused with one key once
- **WHEN** it is refused a second and a third time, and then a start of it is not refused
- **THEN** after the second refusal one open inbox item for the orchestrator names the change, the reason and the count 2, after the third the same item reads 3 and no second item exists, and after the start the item is closed

### Requirement: `coding-loop/FR-313` - copies of one ask are one inbox entry and one answer

`Inbox.entries/2`, and so `mix lagrange.loop inbox`, SHALL list the
waiting runs of one change and task whose asks share a shape, ids and
numbers aside as in `coding-loop/FR-286`, as one entry: the newest run's
ask and evidence, the count of runs and the short ids of the others.
Runs of other tasks or other ask shapes SHALL stay separate entries. An
answer to any run of such a group (`mix lagrange.loop answer RUN TEXT`)
SHALL resume that run and SHALL withdraw each other run of the group by
`coding-loop/FR-248`, with the ask `withdrawn: answered through RUN` and
a `skipped` event, so no run of the group stays waiting.

#### Scenario: copies list once {#coding-loop/FR-313/S1}
- **GIVEN** three waiting plan runs of change C, task `plan`, whose asks differ only in a token count and a run id, and one waiting run of C with another ask
- **WHEN** `Inbox.entries/2` runs
- **THEN** it returns two entries for C: one naming 3 runs with the newest run's log as evidence and the other two ids, and one for the other ask

#### Scenario: one answer settles the copies {#coding-loop/FR-313/S2}
- **GIVEN** the group of three runs of `coding-loop/FR-313/S1` and a waiting run of another change with the same ask
- **WHEN** the oldest run of the group is answered "split"
- **THEN** that run is answered, the other two have the ask `withdrawn: answered through <its id>` and one `skipped` event each, the group has no entry, and the other change's run still waits

#### Scenario: other tasks stay apart {#coding-loop/FR-313/S3}
- **GIVEN** two waiting runs of change C with the same ask shape, one for task 1.1 and one for task 1.2
- **WHEN** `Inbox.entries/2` runs and the run of task 1.1 is answered
- **THEN** there are two entries, and the run of task 1.2 still waits

### Requirement: `coding-loop/FR-314` - `metrics` counts refused starts and crashed loops

`Status.health_metrics/3` SHALL count, for each UTC day and in the total
row, the `refused_start` events and the `crashed` events of the
repository, by the day each was recorded, as `refused` and `crashed`.
`mix lagrange.loop metrics` SHALL print both on each line and in its
JSON. A day with a refused start or a crashed loop SHALL NOT be
`unattended`.

#### Scenario: a day of refusals and a crash {#coding-loop/FR-314/S1}
- **GIVEN** in the repository on 2026-11-10 two `refused_start` events and one `crashed` event, none of the events `coding-loop/FR-275` reads, and one `refused_start` event of another repository
- **WHEN** `health_metrics(root, 1, ~U[2026-11-10 23:00:00Z])` runs
- **THEN** the day row has `refused` 2, `crashed` 1, `idle_hours` 0.0 and `unattended` false, and the total row has `refused` 2 and `crashed` 1

#### Scenario: the printed line names both {#coding-loop/FR-314/S2}
- **GIVEN** the store of `coding-loop/FR-314/S1` and a second day with neither
- **WHEN** `mix lagrange.loop metrics --days 2` runs, and then with `--json`
- **THEN** the line of 2026-11-10 holds `refused 2  crashed 1` and no `unattended`, the other day's line holds `refused 0  crashed 0` and `unattended`, and the JSON rows carry the same numbers

### Requirement: `coding-loop/FR-315` - the preflight validates the change at the commit the run starts from

The preflight of `coding-loop/FR-021` SHALL validate each change with
`openspec validate CHANGE --strict` over the `openspec/` tree of the
commit the run starts from (the start point of `Runner.run/3`, the base
or `origin/green`), extracted into a temporary directory that is removed
afterwards, and SHALL NOT read the working tree of the loop's checkout
for it. A checkout detached on an older or a newer commit, or with
uncommitted edits under `openspec/`, SHALL neither refuse a change that
validates at the start commit nor admit one that does not. A start
commit that cannot be read SHALL be the one reason "the base ref ... is
missing" that the preflight already gives, not a validation failure.

#### Scenario: a lagging checkout does not refuse a change {#coding-loop/FR-315/S1}
- **GIVEN** a fixture repository whose base holds a valid change C, and the loop's checkout detached on an older commit that has no `openspec/changes/C/`
- **WHEN** the preflight runs for C with the base as its start commit and the real `openspec` validation
- **THEN** it returns no reason, and the checkout's HEAD and working tree are as before

#### Scenario: a checkout does not admit a change the base breaks {#coding-loop/FR-315/S2}
- **GIVEN** a base commit whose change C fails `openspec validate --strict`, and the loop's checkout holding an older, valid copy of C in its working tree
- **WHEN** the preflight runs for C with the base as its start commit
- **THEN** it returns one reason "C fails openspec validate --strict", and no temporary directory of the run is left

### Requirement: `coding-loop/FR-316` - a plan run never lowers a status and never plans work already planned

The watch SHALL NOT start a plan run for a change whose status is past
`approved`, for a change whose `tasks.md` holds a ticked task, or for an
approved change that already holds `tasks.md`, whether or not it has a
`design.md`; `plan: ready` SHALL NOT override a ticked task. Under
`plan_approval: :auto` the plan run of `coding-loop/FR-027` stays for an
approved change with no `tasks.md`. A plan run SHALL NOT write a status
lower than the one the change has at the run's start commit. When the
reviewer of `coding-loop/FR-027` blocks a plan of an approved change, the
run SHALL keep the status, SHALL land nothing on the base, SHALL keep the
plan on its branch `plan/<change>/<run>`, and SHALL open one question for
the person that names the branch and the reviewer's findings; this
replaces `coding-loop/FR-027`'s landing as a draft for a change that was
approved.

#### Scenario: an approved change with tasks and no design is not planned {#coding-loop/FR-316/S1}
- **GIVEN** under `plan_approval: :auto` an approved fixture change holding `proposal.md`, `specs/`, a contract and a `tasks.md` with one ticked and one open task, and no `design.md`
- **WHEN** the watch ticks three times
- **THEN** it starts no plan run of the change and creates no `Loop` row of kind `plan`

#### Scenario: a blocked plan keeps the approval {#coding-loop/FR-316/S2}
- **GIVEN** an approved change with no `tasks.md` under `plan_approval: :auto` and a reviewer that blocks the plan with one finding
- **WHEN** its plan run ends
- **THEN** the base's `.openspec.yaml` of the change still reads `status: approved`, the base head is the commit the run started from, the branch `plan/<change>/<run>` holds the plan, and one open question names that branch and the finding

#### Scenario: no status is lowered {#coding-loop/FR-316/S3}
- **GIVEN** a plan run of a change whose status at the start commit is `approved`, and a planner turn that writes `status: draft` into its `.openspec.yaml`
- **WHEN** the run lands its plan
- **THEN** the landed `.openspec.yaml` reads `status: approved`, and a `status_kept` run event names the status the turn wrote

### Requirement: `coding-loop/FR-317` - plan output reaches the base only through the landing

A plan run SHALL commit only on its own branch, and its commits SHALL
reach the base branch only through the landing of `coding-loop/FR-032`,
as one merge commit whose second parent is the run's branch. No other
code path of the watch or of a plan run SHALL commit, reset or update a
ref on the base branch.

#### Scenario: one merge per landed plan {#coding-loop/FR-317/S1}
- **GIVEN** an approved change with no `tasks.md` whose plan run the reviewer passes
- **WHEN** the run ends
- **THEN** the base moved by exactly one merge commit whose first parent is the start commit and whose second parent is the tip of `plan/<change>/<run>`, and `git log --first-parent` of the base shows no other new commit

#### Scenario: a run that does not land leaves the base alone {#coding-loop/FR-317/S2}
- **GIVEN** a plan run whose landing fails its gate
- **WHEN** the run ends
- **THEN** the base ref is the start commit and the run has a `plan_not_landed` event

### Requirement: `coding-loop/FR-318` - a diverged local base is one inbox item

When the loop's local base branch and its upstream have diverged
(`coding-loop/FR-268`), the watch SHALL keep one open inbox item for the
orchestrator per base branch, keyed `diverged:<branch>`, naming the
branch's and the upstream's commits, the count of commits only on each
side and the subjects of up to five local-only commits, and updated in
place while the divergence lasts. It SHALL close the item on the first
tick that finds the branch equal to, behind or ahead only of its
upstream. `mix lagrange.loop status` SHALL print the same facts on one
line while the item is open. The watch SHALL go on reading the local
branch, as `coding-loop/FR-268` says.

#### Scenario: divergence opens one item {#coding-loop/FR-318/S1}
- **GIVEN** a loop checkout whose `main` holds two commits its upstream lacks and whose upstream gained one commit
- **WHEN** the watch ticks twice
- **THEN** one open item keyed `diverged:main` names both commits, `2` local and `1` upstream and the two local subjects, no second item exists, and `status` prints a line holding `diverged`

#### Scenario: the item closes when the divergence ends {#coding-loop/FR-318/S2}
- **GIVEN** the open item of `coding-loop/FR-318/S1`
- **WHEN** the local commits are reset away by a person so `main` is behind its upstream, and the watch ticks
- **THEN** `main` is fast-forwarded by `coding-loop/FR-268`, the item is closed, and `status` prints no `diverged` line

### Requirement: `coding-loop/FR-319` - the watch reads a product's loop settings only with the code of the same commit

Before the watch moves its checkout onto a new base commit
(`coding-loop/FR-268`) it SHALL compare the Lagrange pin in that
commit's `mix.lock` with the pin of the code its BEAM runs. When they
differ it SHALL NOT move the checkout, SHALL NOT evaluate that commit's
`.gatehouse.exs`, and SHALL start no loop, no plan run and no staging
deploy; it SHALL keep one open inbox item for the orchestrator keyed
`pin:<branch>` naming both pins and the commit; it SHALL then move the
checkout, run `mix deps.get`, and exit with status 75 so its service
starts it on the new pin, the restart path of `coding-loop/FR-310`
(change `restart-the-watch-on-new-code`). A `deps.get` that fails SHALL
leave the checkout on the old commit, keep the item with the command's
last lines, and retry on the next tick, with no exit. Settings that the
running code cannot read SHALL be one reason in the tick and the same
inbox item, not a raise that ends the BEAM. The started watch SHALL
close the item on its first tick at the new pin.

#### Scenario: a new pin stops the watch before it reads the settings {#coding-loop/FR-319/S1}
- **GIVEN** a fixture product checkout whose BEAM runs Lagrange pin A, and a base commit that pins B and adds a `staging: [deploy: ...]` key pin A does not know
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** no `ArgumentError` is raised, the `:start` seam is never called, one open item keyed `pin:main` names A, B and the commit, the checkout is at the new commit after the `deps.get` seam ran, and the watch exits with `{:shutdown, 75}`

#### Scenario: a failed fetch keeps the old code running {#coding-loop/FR-319/S2}
- **GIVEN** the repository of `coding-loop/FR-319/S1` and a `deps.get` seam that fails with "could not fetch"
- **WHEN** the watch ticks twice
- **THEN** the checkout stays on the old commit, the watch does not exit, the same single item holds "could not fetch", and the seam ran once per tick

#### Scenario: unreadable settings are a reason, not a crash {#coding-loop/FR-319/S3}
- **GIVEN** a checkout at the running pin whose `.gatehouse.exs` holds a `loop:` key the code rejects
- **WHEN** the watch ticks
- **THEN** the tick returns with the rejection as its one waiting reason, starts nothing, the item names the key, and the watch keeps ticking
