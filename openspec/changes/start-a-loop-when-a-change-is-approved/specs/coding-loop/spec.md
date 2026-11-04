## ADDED Requirements

### Requirement: `coding-loop/FR-015` — the watch starts an approved unattended change from the base

`mix lagrange.loop watch` SHALL, at a configured interval, fetch the
product's base ref and start one loop for each change whose metadata on
that ref reads `status: approved` and `autonomy: unattended`, read
through the product's dialect (`verification/FR-999`), and that has no
live or finished loop. A change on a branch other than the base SHALL
start nothing. Each start SHALL be a run event naming the ref and commit
it was read from.

#### Scenario: an approved unattended change {#coding-loop/FR-015/S1}
- **GIVEN** the base holds change C with `status: approved` and `autonomy: unattended`
- **WHEN** the watch reads the base twice
- **THEN** one loop runs change C, and its first event names the base's commit

#### Scenario: approved on a feature branch only {#coding-loop/FR-015/S2}
- **WHEN** change C is approved on a branch that is not the base, and the base holds it as a draft
- **THEN** the watch starts nothing for C

#### Scenario: a dialect's names {#coding-loop/FR-015/S3}
- **GIVEN** a product whose dialect maps status to `x-status` and autonomy to `x-autonomy`
- **WHEN** the base holds a change with `x-status: approved` and `x-autonomy: unattended`
- **THEN** the watch starts its loop

### Requirement: `coding-loop/FR-016` — the watch never starts an attended change

The watch SHALL NOT start a change whose autonomy is `attended` or
`human-authored`, or the dialect's name for either; `status` SHALL list
it as approved and waiting for a person's `run`. The watch SHALL start
nothing while it is paused or past the machine's limits
(`coding-loop/FR-011`, `coding-loop/FR-012`).

#### Scenario: an attended change {#coding-loop/FR-016/S1}
- **WHEN** the base holds an approved change with `autonomy: attended`
- **THEN** the watch starts no loop for it, and `status` lists it as waiting for a person

#### Scenario: a paused machine {#coding-loop/FR-016/S2}
- **GIVEN** `pause --all` in effect
- **WHEN** an approved unattended change reaches the base
- **THEN** the watch starts its loop only after `resume --all`

### Requirement: `coding-loop/FR-017` — a plan run fills design, tasks and contract and waits for approval

`mix lagrange.loop plan --change ID` SHALL run a planner in a worktree on
a branch `plan/<change>/<run>` cut from the base. The run's check SHALL
run `openspec validate --strict` and the product's process gate, and
SHALL fail on any edit outside the change's `design.md`, `tasks.md` and
contract. A failed check SHALL resume the same planner session, as
`coding-loop/FR-004` does for a coder. A plan whose check passed SHALL
wait on a person with an ask naming its branch. The watch SHALL start one
plan run for a change whose metadata on the base reads `status: draft`
and `plan: ready`, and none for a draft without the marker.

#### Scenario: a plan for a marked draft {#coding-loop/FR-017/S1}
- **GIVEN** the base holds draft C with a proposal, specs and `plan: ready`
- **WHEN** the watch reads the base
- **THEN** one plan run starts for C, and its branch adds `design.md`, `tasks.md` and the contract

#### Scenario: a planner edits a spec {#coding-loop/FR-017/S2}
- **WHEN** the planner's diff changes a file under the change's `specs/`
- **THEN** the check fails naming that file, and the repair resumes the same planner session

#### Scenario: an unmarked draft {#coding-loop/FR-017/S3}
- **WHEN** the base holds draft C without `plan: ready`
- **THEN** the watch starts no plan run for C

### Requirement: `coding-loop/FR-018` — only a person approves, and the loop never merges

Answering a plan's ask with approval SHALL commit `status: approved`, or
the dialect's name for it, on the plan's branch with the answering
person named in the commit, and change nothing else. Answering with any
other words SHALL resume the planner's session with them. The loop SHALL
NOT merge into the base, push, or approve a plan by itself; the watch
SHALL start the change only once the approval is on the base.

#### Scenario: approval {#coding-loop/FR-018/S1}
- **WHEN** a person answers a passed plan's ask with approval
- **THEN** the plan branch gains one commit setting the status to approved and naming that person, the base is unchanged, and no loop starts

#### Scenario: the merge starts the loop {#coding-loop/FR-018/S2}
- **GIVEN** an approved plan branch for an unattended change
- **WHEN** a person merges it into the base and the watch next reads the base
- **THEN** the loop for that change starts

#### Scenario: a correction {#coding-loop/FR-018/S3}
- **WHEN** a person answers a plan's ask with "split task 2.1 in two"
- **THEN** the planner's session resumes with those words, and no status changes
