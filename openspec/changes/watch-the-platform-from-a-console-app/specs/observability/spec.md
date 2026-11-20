## ADDED Requirements

### Requirement: `observability/FR-022` - a loop host reports its changes, waits, runs and land queue as state

A host that runs a coding loop SHALL report, once a minute, one state record per open OpenSpec change of each repository it serves (status, level, depends_on, tasks ticked of total, who approved it and days in status), per open hold, ask and item (its kind and addressee), per running task run, per land queue entry (its position, and for the entry being landed the lander's step and that step's start), and per run kind the median wall time of its last 5 green runs on that host. It SHALL also report one state record per running gate run, subagent, heavy seat run and deploy, under `gate.run/<id>`, `agent.run/<id>`, `seat.run/<id>` and `deploy.run/<id>`, with its repository, its kind, its start and, for a subagent, its orchestrator session; per host and kind the median under `seat.median/<host>/<kind>`; per repository its loop slots under `loop.slots/<host>/<repo>`; per account it uses, one record `account.limit/<account>` with the used share of the current limit window and the window's name; and the `openspec.change` value SHALL carry the change's estimate and its tokens and dollars spent, summed from the loop's turn records. It SHALL report a closed subject once with the value `closed`. Its gate runs SHALL keep arriving as events through the forwarded event log. For a source whose forwarded events carry actor `orchestrator`, the ingest SHALL derive one state per lane under `lane.run/<source>/<repo>/<lane>` from its `gate_step`, `gate_run` and `task_landed` events: while a gate runs, the gate and its start; after the gate ends, idle with its last result; `closed` after `task_landed`; the main branch skipped. Per gate it SHALL derive the median wall time of its last 5 passed runs on that source under `gate.median/<source>/<gate>`.

#### Scenario: a change moving to in-progress is one state change {#observability/FR-022/S1}
- **GIVEN** a loop host whose repository holds change `c1` with status `approved`
- **WHEN** the loop claims `c1` and the host reports twice in the next two minutes
- **THEN** the subject `openspec.change/c1` reads `in-progress` and its history holds one change, from `approved` to `in-progress`

#### Scenario: a lifted hold is reported closed once {#observability/FR-022/S2}
- **GIVEN** an open hold on change `c2` reported as state
- **WHEN** the hold is lifted and the host reports three times
- **THEN** the subject of that hold reads `closed` and its history holds one change to `closed`

#### Scenario: the lander's step is reported with its start {#observability/FR-022/S3}
- **GIVEN** a land queue holding `land/a` being landed at its prepush step and `land/b` queued
- **WHEN** the host reports
- **THEN** the subject of `land/a` reads position 1, step `prepush` and the step's start, and the subject of `land/b` reads position 2 with no step

#### Scenario: a running subagent is state until it ends {#observability/FR-022/S4}
- **GIVEN** a loop host whose orchestrator session `o1` starts subagent `a1`
- **WHEN** the host reports while `a1` runs and again after it ends
- **THEN** the subject `agent.run/a1` reads its repository, kind, start and session `o1`, and then reads `closed` once

#### Scenario: an account's limit use and a change's spend are state {#observability/FR-022/S5}
- **GIVEN** a loop host using account `acc1` at 40 % of its weekly window, and change `c3` whose turns spent 1200 tokens
- **WHEN** the host reports
- **THEN** the subject `account.limit/acc1` reads used `0.4` and window `weekly`, and `openspec.change/c3` carries tokens spent `1200` and its dollars


#### Scenario: an orchestrator's lane is state while it gates {#observability/FR-022/S6}
- **GIVEN** a Mac whose orchestrator lane `lane/a` writes a `precommit` step that ended at 10:00:10 after 4 s, beside a step on `main` and a `loop` actor's step on `lane/b`
- **WHEN** the ingest keeps the batch, and then the batch holding that run's `gate_run`
- **THEN** `lane.run/<mac>/lagrange/lane/a` reads gate `precommit` since 10:00:06, then no gate and the last result `precommit passed`; no subject is written for `lane/b` or `main`