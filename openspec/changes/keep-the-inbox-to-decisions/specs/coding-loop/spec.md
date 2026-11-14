## ADDED Requirements

### Requirement: `coding-loop/FR-421` - the inbox holds decisions, and `status` holds the waits

`mix lagrange.loop inbox` SHALL list only items addressed to `person` or `orchestrator` that ask a decision, and the notices of `coding-loop/FR-054`; a change the watch leaves waiting, the effect of a hold on a change, a claim and a withdrawn ask SHALL NOT be inbox items. `mix lagrange.loop status` SHALL list each change the watch leaves waiting under `Waiting:`, one line each, with its reason in the form of `coding-loop/FR-422`. A waiting change that only a decision moves SHALL instead be one inbox item for the orchestrator that names the decision and how many waiting changes it holds: a change whose loop ended and that the watch does not start again, a change with a `depends_on` name that names no change, and an approved change with no open task that is not archived. A planned draft that holds waiting changes SHALL keep its approval item (`coding-loop/FR-037`), which SHALL add how many waiting changes it holds.

#### Scenario: waits and holds leave the inbox {#coding-loop/FR-421/S1}
- **GIVEN** the hold `unprioritized` active, approved change A with no priority, approved change B waiting on approved change C whose loop runs, and one parked run of change D with an ask
- **WHEN** `inbox` and `status` run
- **THEN** the inbox lists only D's ask, and `status` lists A with the hold's reason and B waiting on C under `Waiting:`

#### Scenario: an ended loop is one decision with its count {#coding-loop/FR-421/S2}
- **GIVEN** change E whose loop ended `failed` and that the watch does not start again, and changes F, G and H each waiting on E directly or through one another
- **WHEN** `inbox` runs
- **THEN** it lists one orchestrator item for E that names the ended loop, its outcome and "holds 3 waiting changes", and no item for F, G or H

#### Scenario: a draft's approval names what it holds {#coding-loop/FR-421/S3}
- **GIVEN** planned draft P and approved changes Q and R that depend on P
- **WHEN** `inbox` runs
- **THEN** P's approval item adds "holds 2 waiting changes" and neither Q nor R has an item

#### Scenario: nothing to decide {#coding-loop/FR-421/S4}
- **GIVEN** approved changes that wait only on running loops and on the machine's limit, and no ask
- **WHEN** `inbox` runs
- **THEN** it prints `nothing waits on a decision` and `status` lists each waiting change

### Requirement: `coding-loop/FR-422` - a blocked change names its direct blocker and its root blocker, not the chain

Wherever the loop states that a change waits on its dependencies, the reason SHALL name the direct blocker, the first open dependency in roadmap order with its state, and the root blocker, the first change reached through open dependencies that waits on no open dependency itself, with its state and the count of distinct changes between the two, and SHALL name no other change of the chain. When the change has more than one open dependency, the reason SHALL add the count of the others. The reason SHALL be built visiting each change at most once, so its length does not grow with the depth or the branching of the dependency graph.

#### Scenario: a deep chain {#coding-loop/FR-422/S1}
- **GIVEN** approved changes C1 to C25 where each C(n) depends on C(n+1), and C25 a draft
- **WHEN** the watch decides the starts
- **THEN** C1's reason names C2 and its state, C25 as `a draft` and 23 changes between, names no other change, and is under 300 bytes

#### Scenario: a diamond is visited once {#coding-loop/FR-422/S2}
- **GIVEN** 12 layers of approved changes where each change of a layer depends on both changes of the next layer, and one draft at the bottom
- **WHEN** the watch decides the starts
- **THEN** each reason names one direct blocker, the draft as root, the count of the other open dependency and the distinct count between, and is under 300 bytes

#### Scenario: the direct blocker is the root {#coding-loop/FR-422/S3}
- **GIVEN** approved change A depending only on draft B, which depends on nothing open
- **WHEN** the watch decides the starts
- **THEN** A's reason is `waiting on B, a draft` and names no root apart from B

### Requirement: `coding-loop/FR-423` - one item for a shared cause across changes

Inbox items of the same addressee and two or more changes whose reasons share a shape once change names, task ids, run ids and numbers are taken out SHALL be listed as one cause item: the reason of the newest item, the count of changes, at most five change names and `mix lagrange.loop inbox --cause KEY`. `inbox --cause KEY` SHALL list that cause's items, one per change. Grouping SHALL NOT change how an item is answered or decided.

#### Scenario: overflow asks of many changes {#coding-loop/FR-423/S1}
- **GIVEN** parked runs of changes A to K whose asks differ only in the change name, the task id and a token count, all for the orchestrator
- **WHEN** `inbox` runs
- **THEN** it prints one cause item naming 11 changes, five of the names and `inbox --cause KEY`, and `inbox --cause KEY` prints 11 items, one per change

#### Scenario: different addressees stay apart {#coding-loop/FR-423/S2}
- **GIVEN** the same ask shape on change A for the person and on changes B and C for the orchestrator
- **WHEN** `inbox` runs
- **THEN** it prints A's item for the person and one cause item naming B and C for the orchestrator

### Requirement: `coding-loop/FR-424` - one line per item, and one item per change that fails validation

Each text line of `inbox` SHALL be one item of tab-separated fields with no newline and no tab inside a field: a reason of several lines SHALL print its first non-empty line and `(+N lines)`, cut at 400 bytes, and the whole text SHALL stay in the JSON of `coding-loop/FR-425`. A start refused because `openspec validate CHANGE --strict` fails SHALL be one item per change, of kind `invalid`, whose reason names the first error the command printed and the count of the others and whose evidence is the command, and SHALL stay that one item across ticks until the change validates.

#### Scenario: a validation failure of many lines {#coding-loop/FR-424/S1}
- **GIVEN** approved change V whose `.openspec.yaml` names an unknown schema, so `openspec validate V --strict` prints 12 lines
- **WHEN** the watch ticks three times and `inbox` runs
- **THEN** the inbox prints one line for V of kind `invalid` naming the unknown schema, `(+11 lines)` and the command, and every line of the output has the same number of tab-separated fields

#### Scenario: the change is fixed {#coding-loop/FR-424/S2}
- **GIVEN** V's item of S1
- **WHEN** a commit makes V validate and the watch ticks
- **THEN** V's item is closed and `inbox` prints no line for V

### Requirement: `coding-loop/FR-425` - the inbox prints JSON and stops at a byte cap

`mix lagrange.loop inbox --json` SHALL print one JSON object with `items`, each with `addressee`, `kind`, `change`, `tasks`, `reason`, `evidence`, `runs` and `key`, and `more`, and SHALL take `--for` and `--cause` as the text form does; a switch `inbox` does not take SHALL exit 1 naming it. Text and JSON SHALL order items for the person before items for the orchestrator, oldest first in each, and SHALL stop before the first item that would take the output past `inbox_max_bytes` of the loop's configuration (default 16384), ending with `N more items; mix lagrange.loop inbox --all` (in JSON, `more` is N). `inbox --all` SHALL print every item, in either form.

#### Scenario: JSON is emitted {#coding-loop/FR-425/S1}
- **GIVEN** two items, one for the person and one for the orchestrator
- **WHEN** `inbox --json` runs
- **THEN** the output parses as one object whose `items` hold the person's item first and whose `more` is 0

#### Scenario: a switch inbox does not take {#coding-loop/FR-425/S2}
- **GIVEN** any inbox
- **WHEN** `inbox --days 3` runs
- **THEN** it exits 1 naming `--days` and prints no item

#### Scenario: the cap and the rest {#coding-loop/FR-425/S3}
- **GIVEN** 300 items of 200 bytes each and the default cap
- **WHEN** `inbox` and then `inbox --all` run
- **THEN** the first prints at most 16384 bytes ending with `N more items; mix lagrange.loop inbox --all` where N plus the items printed is 300, and the second prints 300 items

## MODIFIED Requirements

### Requirement: `coding-loop/FR-233` - a hold lets the watch start only changes that have a priority

`mix lagrange.loop pause --unprioritized [--by orchestrator] [--reason
TEXT]` SHALL place the hold `unprioritized` for the repository, and
`mix lagrange.loop resume --unprioritized [--by orchestrator]` SHALL lift
it and print how many holds it lifted. While the hold is active, the
watch SHALL NOT start a code loop or a plan run for a change whose
metadata sets no `priority:`, SHALL list each such startable change as
waiting in `status` (`coding-loop/FR-421`) with a reason that names who
set the hold, the reason given and the command that lifts it, and SHALL
start the changes that have a priority as it does without the hold,
within `limits` and the locks.
The generic `resume` SHALL NOT lift this hold. `status` SHALL list every
active hold of the repository with who set it, why and what lifts it.
`mix lagrange.loop run CHANGE` SHALL start the change whatever the hold.

#### Scenario: a change with no priority is skipped {#coding-loop/FR-233/S1}
- **GIVEN** the hold is active and approved, startable changes A with no priority, B with `priority: 2` and C with `priority: 1`
- **WHEN** the watch decides the starts
- **THEN** it starts C then B, and lists A as waiting with the reason of the hold

#### Scenario: no hold changes nothing {#coding-loop/FR-233/S2}
- **GIVEN** no hold and the changes of S1
- **WHEN** the watch decides the starts
- **THEN** it starts B, C and A in the order of `coding-loop/FR-016`

#### Scenario: a plan run follows the hold {#coding-loop/FR-233/S3}
- **GIVEN** the hold is active and draft changes A with no priority and B with `priority: 1`, both needing a plan
- **WHEN** the watch decides the starts
- **THEN** it plans B and not A

#### Scenario: pause and resume round-trip {#coding-loop/FR-233/S4}
- **GIVEN** approved changes plain (no priority) and first (`priority: 1`), and `pause --unprioritized --reason hardening` run
- **WHEN** the watch reads the base, then the generic `resume` runs, then `resume --unprioritized`
- **THEN** the first read starts first and lists plain as waiting in `status`, not in the inbox, with the hold's reason; the generic `resume` lifts nothing; and after `resume --unprioritized` the watch starts plain

#### Scenario: a person's run is never held {#coding-loop/FR-233/S5}
- **GIVEN** the hold is active and an approved change with no priority
- **WHEN** a person runs `mix lagrange.loop run` on it
- **THEN** a loop starts it and converges

### Requirement: `coding-loop/FR-313` - copies of one ask are one inbox entry and one answer

`Inbox.entries/2`, and so `mix lagrange.loop inbox`, SHALL list the
waiting runs of one change whose asks share a shape, ids and numbers
aside as in `coding-loop/FR-286`, as one entry, whatever task raised
them: the newest run's ask and evidence, the count of runs, and each
task with the short id of its newest run. The alert and the hold that
`coding-loop/FR-286` opens for the same change and shape SHALL be a note
on that entry naming what lifts the hold, not an entry of their own.
Runs of other ask shapes SHALL stay separate entries. An answer to any
run of one task's group (`mix lagrange.loop answer RUN TEXT`) SHALL
resume that run and SHALL withdraw each other run of the same task and
shape by `coding-loop/FR-248`, with the ask `withdrawn: answered through
RUN` and a `skipped` event, so no run of that task's group stays
waiting; the entry SHALL stay while a run of another of its tasks waits.

#### Scenario: copies list once {#coding-loop/FR-313/S1}
- **GIVEN** three waiting plan runs of change C, task `plan`, whose asks differ only in a token count and a run id, and one waiting run of C with another ask
- **WHEN** `Inbox.entries/2` runs
- **THEN** it returns two entries for C: one naming 3 runs with the newest run's log as evidence and the other two ids, and one for the other ask

#### Scenario: one answer settles the copies {#coding-loop/FR-313/S2}
- **GIVEN** the group of three runs of `coding-loop/FR-313/S1` and a waiting run of another change with the same ask
- **WHEN** the oldest run of the group is answered "split"
- **THEN** that run is answered, the other two have the ask `withdrawn: answered through <its id>` and one `skipped` event each, the group has no entry, and the other change's run still waits

#### Scenario: other tasks share the entry and keep their answers {#coding-loop/FR-313/S3}
- **GIVEN** two waiting runs of change C with the same ask shape, one for task 1.1 and one for task 1.2
- **WHEN** `Inbox.entries/2` runs, then the run of task 1.1 is answered and it runs again
- **THEN** the first call returns one entry naming tasks 1.1 and 1.2 with their run ids, and the second returns one entry naming only 1.2, whose run still waits

#### Scenario: the same-ask hold is a note {#coding-loop/FR-313/S4}
- **GIVEN** three waiting runs of change C on one ask shape, so the alert and the hold `change:C` of `coding-loop/FR-286` stand
- **WHEN** `inbox` runs
- **THEN** it prints one line for C naming 3 runs and that `resume --change C` lifts the hold, and no separate alert line

### Requirement: `coding-loop/FR-392` - `status` lists the claims with their branch and how to drop a lane's claim

`mix lagrange.loop status` SHALL list every live claim, one line per
claim, with the change, the holder's branch, its host and the age of the
claim, and its JSON form SHALL carry the same as a `claims` list; with no
claim it SHALL list none and say so. For each live claim the watch of
this checkout does not hold, the line SHALL also give the command that
drops it (`mix lagrange.loop release --branch NAME CHANGE`).
`mix lagrange.loop inbox` SHALL list no claim (`coding-loop/FR-421`), and
a claim SHALL NOT run `on_wait` and SHALL NOT keep the loop idle report
open. A lapsed claim (`coding-loop/FR-241`, `coding-loop/FR-344`) SHALL
appear in neither. When the remote does not answer, both SHALL show no
claims and fail nothing.

#### Scenario: status lists a claim with its branch {#coding-loop/FR-392/S1}
- **GIVEN** a claim on C for `lane/x` made on `laptop` 10 minutes ago and the watch's claim on D
- **WHEN** `mix lagrange.loop status` runs, and then with `--json`
- **THEN** both name C with `lane/x`, `laptop` and an age of about 10 minutes, and D with the loop as its holder

#### Scenario: status gives the drop command for a lane's claim {#coding-loop/FR-392/S2}
- **GIVEN** the claims of S1
- **WHEN** `mix lagrange.loop status` and `mix lagrange.loop inbox` run
- **THEN** `status`'s line for C names `mix lagrange.loop release --branch lane/x C` and its line for D names none, the inbox lists neither claim, and `on_wait` did not run

#### Scenario: no claims, a lapsed claim, a silent remote {#coding-loop/FR-392/S3}
- **GIVEN** a remote with no claim, then one holding only a lapsed claim, then one that does not answer
- **WHEN** `status` and `inbox` run against each
- **THEN** none of them lists a claim and none fails, and `inbox` says nothing waits when nothing else does

## RENAMED Requirements

- FROM: `### Requirement: `coding-loop/FR-392` - `status` lists the claims with their branch and `inbox` shows each one the loop does not hold`
- TO: `### Requirement: `coding-loop/FR-392` - `status` lists the claims with their branch and how to drop a lane's claim`
