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

### Requirement: `coding-loop/FR-025` — when nothing can start, the loop reports once and a steward drafts maintenance

When the watch finds nothing to start or plan and no loop is live, it
SHALL run `on_wait` once per base commit with a digest: open asks and
change requests, drafts waiting for approval with their spec review
findings, and approved changes that wait with the reason. It SHALL then
run each of the product's `on_idle` commands once per base commit within
the machine's limits, recording their output as run events. For an
`on_idle` entry marked `steward: true`, a steward session SHALL receive
the command's findings and MAY write maintenance drafts: a proposal and
tasks, metadata `origin: agent` and `blast_radius: contained`, and no
`specs/` folder and no contract. The watch SHALL keep at most
`steward_open` (default 3) agent drafts open, SHALL stop the steward
until a person's commit reaches the base once the last `steward_misses`
(default 3) agent drafts were closed by a person or blocked by spec
review, and SHALL stop it for the day past `steward_tokens`. The steward
SHALL NOT approve, and SHALL NOT edit a draft it did not write.
`mix lagrange.loop close CHANGE --note TEXT` SHALL remove a draft from
the base in one commit naming the person and the note.

#### Scenario: an empty queue {#coding-loop/FR-025/S1}
- **GIVEN** two drafts waiting for approval, one open ask, and nothing startable
- **WHEN** the watch reads the same base three times
- **THEN** `on_wait` ran once with both drafts and the ask, and each `on_idle` command ran once

#### Scenario: a new base commit {#coding-loop/FR-025/S2}
- **GIVEN** the digest was sent for commit A
- **WHEN** the base moves to commit B and nothing becomes startable
- **THEN** `on_wait` runs once more with the digest for B

#### Scenario: a steward draft {#coding-loop/FR-025/S3}
- **GIVEN** a `steward: true` entry whose command reports two surviving mutants in one module
- **WHEN** the steward runs
- **THEN** the base gains one draft with `origin: agent`, a proposal and tasks naming the mutants, and no `specs/` folder

#### Scenario: the steward stops when it misses {#coding-loop/FR-025/S4}
- **GIVEN** a person closed the steward's last three drafts
- **WHEN** the watch idles on the same base again
- **THEN** no steward session starts, and the digest says why

#### Scenario: a steward writes a spec {#coding-loop/FR-025/S5}
- **WHEN** the steward's draft holds a `specs/` folder or a contract
- **THEN** its check fails naming the file, and nothing reaches the base

### Requirement: `coding-loop/FR-027` — an agent reviews a draft's specification before a person approves it

When a draft that holds its design, tasks and contract reaches the base,
the watch SHALL start a spec reviewer: a fresh session whose tools cannot
write, holding the draft, the base's specifications and the other open
drafts' specs. It SHALL answer with findings shaped as the gate's and
marked blocking or advisory, for at least: a requirement that contradicts
an archived one, a scenario with no observable outcome, a requirement
with no scenario, a contract scenario that names no spec scenario, and
two open drafts that change one requirement. Blocking findings on the
design, tasks or contract SHALL go to one plan repair run; the rest SHALL
be stored with the draft, printed by the approve command before it
approves, and sent in the digest. A finding SHALL NOT stop a person's
approval. A new commit to the draft SHALL start a new review.

#### Scenario: a contradiction {#coding-loop/FR-027/S1}
- **GIVEN** an archived requirement that a draft's requirement contradicts
- **WHEN** the spec reviewer runs
- **THEN** a blocking finding names both requirements, and `approve` prints it before approving

#### Scenario: a weak task list {#coding-loop/FR-027/S2}
- **WHEN** the spec reviewer finds a contract scenario that no task verifies
- **THEN** one plan repair run receives the finding, and the draft is reviewed again after it

#### Scenario: the reviewer cannot write {#coding-loop/FR-027/S3}
- **WHEN** the scripted spec reviewer tries to edit a file
- **THEN** the call is denied and the draft is unchanged
