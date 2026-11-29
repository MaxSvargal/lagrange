## MODIFIED Requirements

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) task runs of a stream that converged or parked for their own cause (`coding-loop/FR-442`), the loop SHALL hold when the median tokens per converged task exceeds `cost_ceiling`, or the share of own parks exceeds `park_ceiling` (default 0.3); a park on a dependency, a person, a machine, the host (`coding-loop/FR-499`) or the base (`coding-loop/FR-629`) and a task skipped by `coding-loop/FR-235` or `coding-loop/FR-443` SHALL take no place in the window. A change with no `stream:` SHALL be a stream of its own, and `cost_ceiling` SHALL have no default; unset, only the share of own parks is read. A share breach where one change owns more than half of the window's own parks SHALL place the hold `breaker:<change>` on that change alone, and any other breach SHALL place `stream:<name>`; the hold (`coding-loop/FR-011`) SHALL name the number and its ceiling, and the watch SHALL start nothing it holds except the probe of `coding-loop/FR-498`. Only a converged probe, a reread under `coding-loop/FR-499`, `resume --stream NAME` or `resume --change NAME` SHALL lift the hold, and a lift SHALL start the window afresh. The placing and the lift SHALL be seen as `coding-loop/FR-445` and `coding-loop/FR-500` state.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** a stream of changes A, B and C whose last ten task runs hold four own parks, two of A, one of B and one of C
- **WHEN** the watch reads the base
- **THEN** the hold `stream:<name>` is placed naming 0.4 and 0.3

#### Scenario: no ceiling {#coding-loop/FR-031/S3}
- **GIVEN** no `cost_ceiling` and a change with no `stream:` whose last ten converged tasks used 900000 tokens each
- **WHEN** the watch reads the base
- **THEN** nothing is held

#### Scenario: parks on a machine and a dependency are not counted {#coding-loop/FR-031/S4}
- **GIVEN** a stream whose last 14 ended task runs are 8 converged runs, 4 parks with cause `machine` and 2 parks with cause `dependency`
- **WHEN** the watch reads the base
- **THEN** nothing is held, because the window holds 8 runs, fewer than `cost_window`

#### Scenario: one change at fault is held alone {#coding-loop/FR-031/S5}
- **GIVEN** a stream of changes A and B whose last ten task runs hold four own parks, all of A
- **WHEN** the watch reads the base
- **THEN** the hold `breaker:A` is placed, no hold `stream:<name>` is placed, and B still starts

#### Scenario: a cooled-off hold is probed, not lifted {#coding-loop/FR-031/S6}
- **GIVEN** a hold `stream:core` placed with `breaker_hold: 2h` and a clock moved 2 hours and 1 minute on
- **WHEN** the watch ticks
- **THEN** the hold is still active, and exactly one task run of `core` starts, as its probe

### Requirement: `coding-loop/FR-442` - a park records whether its cause is the task's own

The closing note's schema SHALL take `blocked_on`, one of `task`, `dependency`, `person` and `machine` (default `task`), with `blocked_ref` naming the change, the task or the resource. The loop SHALL record a park's cause on its `verdict` event as `cause` and SHALL keep the agent's claim only when the base confirms it: `dependency` when `blocked_ref` names a change under `openspec/changes/` that is not archived or an open task of the same change, `person` when the park's ask is addressed to the person, and `machine` when `blocked_ref` names a resource of `loop: [resources:]` that the host profile does not list. A park or a harness fault the platform attributes to the host SHALL be recorded with cause `host` as `coding-loop/FR-499` states, whatever the closing note claims. A park the platform attributes to a red base under `coding-loop/FR-629` SHALL be recorded with cause `base` and the base commit. Any other park, an unconfirmed claim, a refusal, a stall and any other harness fault SHALL be recorded with cause `task` and SHALL count as the task's own; an unconfirmed claim SHALL also keep `claimed` with the agent's value.

#### Scenario: a confirmed machine cause {#coding-loop/FR-442/S1}
- **GIVEN** `loop: [resources: [onec_stand: "a 1C stand"]]`, a host profile with no resources, and a task whose closing note sets `blocked_on: machine` and `blocked_ref: onec_stand`
- **WHEN** the run parks
- **THEN** its `verdict` event holds `cause: machine` and `blocked_ref: onec_stand`

#### Scenario: an unconfirmed cause counts as the task's own {#coding-loop/FR-442/S2}
- **GIVEN** the setting of S1 and a closing note with `blocked_on: machine` and `blocked_ref: gpu`
- **WHEN** the run parks
- **THEN** its event holds `cause: task` and `claimed: machine`

#### Scenario: a dependency that already landed {#coding-loop/FR-442/S3}
- **GIVEN** a closing note with `blocked_on: dependency` naming change X, once with X under `openspec/changes/` and once with X archived
- **WHEN** each run parks
- **THEN** the first event holds `cause: dependency` and the second `cause: task`

#### Scenario: a note with no cause {#coding-loop/FR-442/S4}
- **GIVEN** a closing note with `blocked` text and no `blocked_on`
- **WHEN** the run parks
- **THEN** its event holds `cause: task`

#### Scenario: the host's evidence wins over the note {#coding-loop/FR-442/S5}
- **GIVEN** a task whose gate check ended on the environment kind `disk` and whose closing note sets `blocked_on: dependency` naming an unarchived change
- **WHEN** the run parks
- **THEN** its event holds `cause: host` and `class: env`, and no `claimed`

#### Scenario: a park on a red base {#coding-loop/FR-442/S6}
- **GIVEN** a run that parked under `coding-loop/FR-629` on base commit B whose finish gate verdict failed
- **WHEN** the loop records the park
- **THEN** its `verdict` event has cause `base` and names B, and the park takes no place in the breaker window

## ADDED Requirements

### Requirement: `coding-loop/FR-498` - a held stream lets one task through after a cool-off

When a breaker hold (`stream:<name>` or `breaker:<change>`) has stood for its cool-off, the watch SHALL start one probe: one task run of the first change of the hold that the watch would otherwise start, in a loop that ends after that task run, and SHALL start no second probe of the hold while one is live. The first cool-off SHALL be `breaker_hold` (default 2 hours). A probe that converges SHALL lift the hold with `lifted_by: probe`; a probe that parks for its own cause or ends on an own harness fault SHALL keep the hold and double the cool-off, at most `breaker_hold_max` (default 48 hours); a probe that ends on a host fault (`coding-loop/FR-499`) or ends with no task run ended SHALL keep the hold and its cool-off. Each probe start and each probe end SHALL be one event naming the hold, the change, the task, the outcome and the next probe time, and the next probe time SHALL survive a restart of the watch.

#### Scenario: one task through after the cool-off {#coding-loop/FR-498/S1}
- **GIVEN** `breaker_hold: 2h`, the hold `stream:core` placed at 02:00, and the approved changes A (open tasks 2.1 and 2.2) and B of `core`, A first in the watch's order
- **WHEN** the watch ticks at 03:59 and again at 04:01
- **THEN** the first tick starts nothing of `core`; the second starts one loop of A that runs task 2.1 only, writes one `breaker_probe` event naming `stream:core`, A and 2.1, starts no loop of B, and leaves the hold active

#### Scenario: a converged probe lifts the hold {#coding-loop/FR-498/S2}
- **GIVEN** the probe of S1
- **WHEN** task 2.1 closes and the watch ticks
- **THEN** the hold is lifted with `lifted_by: probe`, one `breaker_probe_end` event holds outcome `converged`, the tick starts A for task 2.2 and starts B, and the breaker's window read after the lift counts 0 task runs

#### Scenario: an own park doubles the cool-off up to the cap {#coding-loop/FR-498/S3}
- **GIVEN** the probe of S1, `breaker_hold_max: 48h`, and a probe that parks for its own cause each time it runs, five times in a row
- **WHEN** the watch ticks after each park
- **THEN** the hold stays active, and the next probe of each `breaker_probe_end` event is 4, 8, 16, 32 and 48 hours after that probe's park

#### Scenario: a probe the host failed keeps the cool-off {#coding-loop/FR-498/S4}
- **GIVEN** the probe of S1
- **WHEN** its gate check ends on the environment kind `disk` at 04:30, the next probe at 06:30 parks for its own cause at 07:00, and the watch ticks after each
- **THEN** the first `breaker_probe_end` event holds outcome `host` and next probe 06:30, and the second holds outcome `parked` and next probe 11:00

#### Scenario: one probe at a time, across a restart {#coding-loop/FR-498/S5}
- **GIVEN** the probe of S1 live
- **WHEN** the watch ticks at 04:05, the watch restarts and ticks at 04:06, and the probe's loop is then killed at 04:10 with no task run ended
- **THEN** neither tick starts a second loop of `core`, and the next tick writes one `breaker_probe_end` event with outcome `none` and next probe 06:10

### Requirement: `coding-loop/FR-499` - a fault the platform attributes to the host is not the stream's

The loop SHALL record a park or a harness fault with `cause: host`, a `class` of `env`, `load` or `lost`, and `fault` naming the evidence only on the platform's own evidence: a gate check that ended on the environment (`load` for the heavy queue, `env` for every other kind), a gate or preflight run that exited 75, a heavy-queue run the host lost (`lost`), a restore of a kept tree the worktree refused (`env`), a foreign red that stood after a rebuild on a green base, or a rebuild that failed (`coding-loop/FR-629`, `env`, `fault` naming the slot), or a host verdict row of the task's run that `coding-loop/FR-354` classifies `env`, `load` or `lost`. A turn error, a closing note and any other text of the agent SHALL NOT set `cause: host`. An event with `cause: host` SHALL take no place in the breaker window. An event written with no `cause` SHALL be read as `host` when its data carries the same evidence, an `environment` key or a harness fault reason of a refused restore, and as `task` otherwise. On each tick the watch SHALL reread the window of every active breaker hold placed by the loop under this rule, and SHALL lift a hold that no longer breaches with `lifted_by: loop` and one event naming the share reread and its ceiling.

#### Scenario: host faults leave the window {#coding-loop/FR-499/S1}
- **GIVEN** a stream whose last 14 ended task runs are 8 converged runs, 2 own parks, and 4 host events: a gate check ended on `heavy_run`, a preflight exit 75, a refused restore of a kept tree, and a host verdict row classified `env` for a missing browser
- **WHEN** the watch reads the base
- **THEN** nothing is held, and the window is the 10 runs that are not host events, with an own park share of 0.2

#### Scenario: each source gets its class {#coding-loop/FR-499/S2}
- **GIVEN** six task runs that end on, in turn, a gate check of kind `heavy_run`, a gate check of kind `disk`, a gate run that exited 75, a refused restore of kept ref `loop/c/1-2.1`, a host verdict row classified `lost`, and a turn error of the agent CLI reading `No space left on device`
- **WHEN** each run ends
- **THEN** the events hold `host`/`load`, `host`/`env`, `host`/`env`, `host`/`env` with `fault` naming `loop/c/1-2.1`, `host`/`lost`, and cause `task` for the turn error

#### Scenario: events written before the rule {#coding-loop/FR-499/S3}
- **GIVEN** three events with no `cause`: a `verdict` event with `environment: docker`, a `harness_fault` whose reason reads `restore loop/x/1-2.1: ... uncommitted changes in a.ex`, and a `harness_fault` whose reason reads `turn timed out`
- **WHEN** the breaker reads them
- **THEN** it reads the first two as `host`/`env` and the third as `task`

#### Scenario: a hold placed on host faults lifts on the next tick {#coding-loop/FR-499/S4}
- **GIVEN** the hold `stream:runtime` placed by the loop on a share of 0.6, where the last 14 runs are 8 converged runs, 2 own parks and 4 events with no `cause` and an `environment` key, and the hold `stream:core` placed by the loop on a window whose reread share is 0.5
- **WHEN** the watch ticks
- **THEN** `stream:runtime` is lifted with `lifted_by: loop` and one event naming 0.2 and 0.3, `stream:core` stays active, and no event is written for it

### Requirement: `coding-loop/FR-500` - a held stream says its share, its last parks and its next probe

For each active breaker hold, `status` SHALL print one line, `status --json` one object, and the orchestrator brief's holds section the same line, naming the target, the share of own parks and `park_ceiling` (or the median and `cost_ceiling`), the reasons of the three newest own parks of its window, newest first, each with its change and task and cut to 120 bytes, the count of host events (`coding-loop/FR-499`) its window left out, and either the next probe time with the cool-off or the live probe with its change, task and start. The line SHALL be read from the loop's database when it is printed, not from the reason the hold was placed with.

#### Scenario: a held stream in status {#coding-loop/FR-500/S1}
- **GIVEN** the hold `stream:core` over a window of 10 runs with 6 own parks whose reasons are r1 to r6 from oldest to newest, 3 host events left out, and a next probe at 2026-11-16T06:00:00Z after a cool-off of 4 hours
- **WHEN** `status` and `status --json` run
- **THEN** `status` prints one line for `stream:core` naming 0.6, 0.3, r6, r5 and r4 in that order and not r3, `3 host faults not counted` and `next probe 2026-11-16T06:00:00Z (cool-off 4h)`, and the JSON object holds `share: 0.6`, `ceiling: 0.3`, three `parks`, `host_faults: 3` and `next_probe_at: "2026-11-16T06:00:00Z"`

#### Scenario: the brief carries the same line, cut {#coding-loop/FR-500/S2}
- **GIVEN** the hold of S1 where r6 is 400 bytes long
- **WHEN** the orchestrator brief is printed
- **THEN** its holds section holds the line of S1, with r6 cut to its first 117 bytes followed by `...`

#### Scenario: a live probe is named instead of the next probe {#coding-loop/FR-500/S3}
- **GIVEN** the probe of `coding-loop/FR-498/S1` live
- **WHEN** `status` runs
- **THEN** the line for `stream:core` names `probe running: A 2.1 since 04:01` and no next probe time

#### Scenario: a lifted hold leaves status {#coding-loop/FR-500/S4}
- **GIVEN** the hold `stream:runtime` of `coding-loop/FR-499/S4`
- **WHEN** the watch ticks and `status` runs
- **THEN** `status` prints no line for `stream:runtime`
