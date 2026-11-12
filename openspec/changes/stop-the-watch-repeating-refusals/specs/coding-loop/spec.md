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
