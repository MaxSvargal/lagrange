## Why

An SCR is how a plan's text changes after approval. When the person or
the orchestrator accepts one, they apply it, and an SCR that covers a
task (`Covers: openspec/changes/<id>/tasks.md#<n>`) rewrites that task.
`Gatehouse.OpenSpec.TaskLedger` (`verification/FR-1004`) cannot tell that
rewrite from any other. On `lane/wave-risks` (b736635d2, 2026-11-06)
`mix precommit` reports three accepted SCRs' rewrites as findings:

    task_ledger  warned  ... close-the-gateway-descriptor-gaps changed the text of task 8.2 since main ...
                         ... hand-running-sandboxes-to-a-new-gateway changed the text of task 2.3 ...
                         ... keep-one-copy-of-the-tooling changed the text of task 4.3 ...

For a person the step warns, so the warning becomes noise beside real
findings. For an agent it blocks, so an agent can never carry out an
accepted SCR's task text, even when the orchestrator asks it to.

## What Changes

- `task_ledger` accepts a changed task text when an accepted SCR covers
  that task: a `Covers:` line names `<tasks path>#<task number>`, and the
  SCR holds `Decision: accepted ...`, `Status: accepted` or `Status:
  applied`.
- For an agent actor, the SCR counts only if the base already holds it
  accepted. An acceptance the agent's own diff adds does not count, so an
  agent cannot sanction its own rewrite.
- A rejected or undecided SCR, an SCR covering another task, a lost task
  and a tick without its lines are judged as today.

## Non-Goals

- Deciding who may write a `Decision:` line. The actor is
  `GATEHOUSE_ACTOR`'s (`Gatehouse.Actor`), and hooks keep an agent from
  clearing it; this change trusts that, as every diff check does.
- Lost tasks. An SCR that drops a task stays a finding; deleting work is
  rarer and the person should see it.
- The person queue. `Gatehouse.OpenSpec.PersonQueue` keeps its own rule
  for an open SCR.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1135`.

## Impact

- `gatehouse_openspec` (the only contract app): `Gatehouse.OpenSpec.TaskLedger`
  and a new `Gatehouse.OpenSpec.Scr` holding the `Covers:` and acceptance
  reading.

## Consumers

- Axonn, Reelsberry, RESHER: no edit. An accepted SCR's task rewrite no
  longer warns or blocks. Cost: one read of each SCR file in the tree,
  and of the same file at the base for an agent, per gate run that
  touches a `tasks.md`.
