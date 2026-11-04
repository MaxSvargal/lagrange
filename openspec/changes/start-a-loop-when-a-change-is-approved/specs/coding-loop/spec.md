## ADDED Requirements

### Requirement: `coding-loop/FR-015` — the watch starts an approved change once its dependencies are archived

`mix lagrange.loop watch` SHALL, at a configured interval, fetch the
product's base and start one loop for each change whose metadata on the
base reads approved, read through the product's dialect
(`verification/FR-999`), whose every `depends_on` is archived on the base,
and that has no live or finished loop. Blast radius SHALL NOT decide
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
- **GIVEN** a product whose dialect maps status to `x-status`
- **WHEN** the base holds a change with `x-status: approved` and `blast_radius: critical` and no open dependency
- **THEN** the watch starts its loop

### Requirement: `coding-loop/FR-016` — streams and exclusive changes bound what runs side by side

The watch SHALL start no change whose `stream:` equals that of a live
loop, and no change while a loop of a change with `exclusive: true` is
live; it SHALL start a change with `exclusive: true` only when no loop is
live. Among startable changes it SHALL start the earliest wave of the
derived roadmap first, then the lowest change id. `status` SHALL name the
reason each approved change waits. The watch SHALL start nothing while it
is paused or past the machine's limits (`coding-loop/FR-011`,
`coding-loop/FR-012`).

#### Scenario: one stream {#coding-loop/FR-016/S1}
- **GIVEN** approved changes C and D, both `stream: stock`, with no open dependency
- **WHEN** the watch reads the base
- **THEN** it starts one of them, and `status` lists the other as waiting on stream `stock`

#### Scenario: an exclusive change {#coding-loop/FR-016/S2}
- **GIVEN** a live loop of change C and an approved change E with `exclusive: true`
- **WHEN** the watch reads the base
- **THEN** E waits until C's loop ends, and while E runs nothing else starts

#### Scenario: a paused machine {#coding-loop/FR-016/S3}
- **GIVEN** `pause --all` in effect
- **WHEN** an approved change becomes startable
- **THEN** the watch starts its loop only after `resume --all`

### Requirement: `coding-loop/FR-017` — the loop plans a draft and brings the plan to the base

The watch SHALL start one plan run for a draft on the base that has a
proposal and specs and lacks its design, tasks or contract, or that reads
`plan: ready`. The plan run SHALL work on a branch `plan/<change>/<run>`;
its check SHALL run `openspec validate --strict` and the product's process
gate, and SHALL fail on any change outside the change's `design.md`,
`tasks.md` and contract. A failed check SHALL resume the same planner
session. A passed plan SHALL reach the base as a finished change does
(`coding-loop/FR-020`), with the status still draft and `plan: ready`
removed. `mix lagrange.loop plan --change ID --note TEXT` SHALL start a
plan run whose planner receives the note.

#### Scenario: a draft without tasks {#coding-loop/FR-017/S1}
- **GIVEN** the base holds draft C with a proposal and specs and no `tasks.md`
- **WHEN** the watch reads the base
- **THEN** one plan run starts for C, and after it passes the base holds C's `design.md`, `tasks.md` and contract with C still a draft

#### Scenario: a planner edits a spec {#coding-loop/FR-017/S2}
- **WHEN** the planner's diff changes a file under the change's `specs/`
- **THEN** the check fails naming that file, and the repair resumes the same planner session

#### Scenario: a planned draft {#coding-loop/FR-017/S3}
- **WHEN** the base holds draft C with design, tasks and contract and no `plan: ready`
- **THEN** the watch starts no plan run for C

### Requirement: `coding-loop/FR-018` — a person approves, the loop starts what was approved

The loop SHALL NOT change a change's status to approved. Its MCP server
SHALL offer an `approve` tool that runs `mix gatehouse.openspec.approve`
with the names given and `--commit` as the person driving the chat, and
every agent session the loop starts SHALL run with `GATEHOUSE_ACTOR=agent`
and without the loop's MCP server. The watch SHALL start an approved
change on its next read of the base after the approval reaches it.

#### Scenario: a wave approved from a chat {#coding-loop/FR-018/S1}
- **GIVEN** three planned drafts on the base with no open dependency among them
- **WHEN** a person's chat calls `approve` with the three
- **THEN** the base gains one approval commit, and the next watch starts the loops the streams and limits allow

#### Scenario: a planner tries to approve {#coding-loop/FR-018/S2}
- **WHEN** a scripted planner writes `status: approved` in its change's metadata
- **THEN** the plan's check fails naming the status line, and nothing reaches the base

### Requirement: `coding-loop/FR-025` — when nothing can start, the loop reports once and runs idle chores

When the watch finds nothing to start or plan and no loop is live, it
SHALL run `on_wait` once per base commit with a digest: open asks and
change requests, drafts waiting for approval, and approved changes that
wait with the reason. It SHALL then run each of the product's `on_idle`
commands once per base commit within the machine's limits, recording
their output as run events. It SHALL NOT start a draft's tasks or create
a change.

#### Scenario: an empty queue {#coding-loop/FR-025/S1}
- **GIVEN** two drafts waiting for approval, one open ask, and nothing startable
- **WHEN** the watch reads the same base three times
- **THEN** `on_wait` ran once with both drafts and the ask, and each `on_idle` command ran once

#### Scenario: a new base commit {#coding-loop/FR-025/S2}
- **GIVEN** the digest was sent for commit A
- **WHEN** the base moves to commit B and nothing becomes startable
- **THEN** `on_wait` runs once more with the digest for B
