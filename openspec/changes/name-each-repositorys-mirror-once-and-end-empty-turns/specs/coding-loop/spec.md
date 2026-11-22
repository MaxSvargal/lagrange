## ADDED Requirements

### Requirement: `coding-loop/FR-781` - a mirror the loop does not read refuses work pushes and names the right one

On a mirror whose line in `/etc/lagrange/mirrors` (`deployment/FR-557`)
names another URL, the loop host role SHALL install a `pre-receive` hook
that refuses a push of any ref under `refs/heads/lane/`, `person/`,
`draft/`, `land/` or `loop/` unless the push is a fleet forward, marked by
`LAGRANGE_FORWARD=1` from the fleet key's forced command. The refusal SHALL
name the product, the loop's mirror URL and the line `git remote set-url
server URL`, and SHALL leave every ref unchanged. `main` and tags SHALL
NOT be refused. `mix gatehouse.lane.push` and the push step of `mix
gatehouse.person` SHALL print the refusal's fix line as their last line.

#### Scenario: a lane push to the wrong mirror {#coding-loop/FR-781/S1}
- **GIVEN** a bare mirror of lagrange whose mirrors file reads `lagrange dev1@130.17.17.61:/srv/git/lagrange.git`, with the hook installed
- **WHEN** a clone pushes `refs/heads/lane/x` and `refs/heads/person/approve-y` without `LAGRANGE_FORWARD`
- **THEN** the push fails, neither ref exists on the mirror, and the output names `dev1@130.17.17.61:/srv/git/lagrange.git` and `git remote set-url server dev1@130.17.17.61:/srv/git/lagrange.git`

#### Scenario: a forward and main pass {#coding-loop/FR-781/S2}
- **GIVEN** the same mirror
- **WHEN** a push of `refs/heads/lane/x` runs with `LAGRANGE_FORWARD=1`, and a push of `refs/heads/main` runs without it
- **THEN** both refs are written

#### Scenario: the lane push names the fix last {#coding-loop/FR-781/S3}
- **GIVEN** a lane worktree with a green precommit verdict whose remote `server` is the mirror of S1
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** it exits non-zero and its last line is `git remote set-url server dev1@130.17.17.61:/srv/git/lagrange.git`

### Requirement: `coding-loop/FR-782` - a coder turn with no edit ends early with a classified cause

A coder turn of a task run that has made no edit tool call
`no_edit_minutes` after it started (a loop setting, default 20, `none`
turning it off) SHALL be halted as a wall halts a turn. Planner and
reviewer turns SHALL NOT be timed. The runner SHALL classify a turn that
made no edit, halted or not, by the first match over its tool results,
newest first: `load_timeout` (a timeout while the load per core was over
`load_per_core`), `compile_failure`, `not_owner`, `missing_tool`,
`conflict`, else `no_progress`, and SHALL record `empty_cause` and
`ended_early` on its `turn` event. After an early end the run SHALL take
today's path for a turn that moved no line, except where its cause has a
path specified elsewhere (`coding-loop/FR-756` for a load red,
`coding-loop/FR-765` for a base conflict).

#### Scenario: a turn that only reads is ended {#coding-loop/FR-782/S1}
- **GIVEN** `no_edit_minutes: 20` and a replayed coder turn that reads files and runs commands for 25 minutes of the fake clock without an edit
- **WHEN** the runner runs the turn
- **THEN** the turn halts at 20 minutes and its `turn` event holds `ended_early: true` and `empty_cause: "no_progress"`

#### Scenario: a turn that edits is not ended {#coding-loop/FR-782/S2}
- **GIVEN** the same setting and a turn whose first edit comes at minute 19 and which runs to minute 30
- **WHEN** the runner runs the turn
- **THEN** it is not halted and its event holds no `empty_cause`

#### Scenario: the newest cause wins {#coding-loop/FR-782/S3}
- **GIVEN** a turn with no edit whose tool results are, oldest first, a `command not found` and then `== Compilation error in file lib/a.ex ==`
- **WHEN** it ends
- **THEN** `empty_cause` is `compile_failure`

#### Scenario: a timeout under load {#coding-loop/FR-782/S4}
- **GIVEN** `load_per_core: 2.0`, a load reader at 77 on 16 cores, and a turn with no edit whose last tool result is an ExUnit timeout after 60000 ms
- **WHEN** it is ended at the deadline
- **THEN** `empty_cause` is `load_timeout`

### Requirement: `coding-loop/FR-783` - the daily figures count each cause of a turn with no edit

The `gate_spend` figures of `coding-loop/FR-527` SHALL add
`no_edit_causes`, the count of the day's coder turns with no edit per
`empty_cause`, and `ended_early`, the count of those halted by
`coding-loop/FR-782`. The status line SHALL follow the no-edit share with
the causes in the order of `coding-loop/FR-782`, omitting zeros, and the
count ended early. A turn event with no `empty_cause` SHALL count under no
cause.

#### Scenario: a day's causes {#coding-loop/FR-783/S1}
- **GIVEN** a day with 4 coder turns, 3 without an edit, causes `load_timeout`, `load_timeout` and `not_owner`, two of them ended early
- **WHEN** the day's `gate_spend` is computed and `status` prints it
- **THEN** `no_edit_causes` reads `load_timeout` 2 and `not_owner` 1, `ended_early` is 2, and the line ends `75% of 4 coder turns made no edit (load_timeout 2, not_owner 1; 2 ended early)`

#### Scenario: older events have no cause {#coding-loop/FR-783/S2}
- **GIVEN** a day whose turn events carry `edited: false` and no `empty_cause`
- **WHEN** the day's `gate_spend` is computed
- **THEN** `no_edit` counts them and `no_edit_causes` is empty
