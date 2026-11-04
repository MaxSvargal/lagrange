## Why

`run-a-change-through-a-coding-loop` starts a loop when a person runs
`mix lagrange.loop run --change ID`, from a terminal or a chat. RESHER's
owner described the work on 2026-11-04 as: specifications are written in
attended sessions, they reach the repository, and that starts planning and
then the unattended work. Two things are missing for that:

- **Nothing starts a loop by itself.** A person who merged an approved
  change still has to open a chat and start it, and a change approved at
  night waits for the morning.
- **Planning has no runner.** A change with a written proposal and specs
  still needs `design.md`, `tasks.md` and a contract before a loop can
  take it, and today a person writes those in a session too.

A push must not be the trigger. A push is a person's act for other
reasons too, and a loop started by every push of a half-written draft
spends the subscription on work nobody asked for and is hard to stop. The
repository already holds the right trigger: a change's lifecycle status,
with `status: approved` and `autonomy: unattended` meaning "ready for an
agent" (`docs/agents/triage-labels.md`).

## What Changes

- **`mix lagrange.loop watch`** reads the product's base ref at an
  interval and starts a loop for each change on it that is approved and
  unattended and has no loop yet. A change that is `attended` or
  `human-authored` is never started by the watch, only by a person's
  `run`. The watch obeys the machine's pause and limits.
- **`mix lagrange.loop plan --change ID`** runs a planner in a worktree on
  a branch `plan/<change>/<run>`. The planner writes the change's design,
  tasks and contract around the proposal and specs a person wrote, and
  the runner grades them with `openspec validate --strict` and the
  product's process gate. A failed check goes back to the same planner
  session. A graded plan waits on a person.
- **Approval stays a person's act.** Answering the plan's ask with
  approval commits `status: approved` on the plan branch and nothing
  else. The loop never merges into the base and never pushes; once a
  person merges the plan, the watch starts its loop.
- **A draft asks for planning by a marker.** The watch starts one plan
  run for a draft whose metadata says `plan: ready`, which the session
  that wrote the specs sets when it is done. A draft without it is left
  alone.
- Status, autonomy and the marker are read through the product's
  OpenSpec dialect (`verification/FR-999`), so RESHER's `x-status` and
  `x-autonomy` work unchanged.

## Non-Goals

- A trigger on push, a hook in the remote, or a webhook. The watch reads
  the base ref; it needs no open port and no remote configuration.
- Merging, pushing or opening a pull request from the loop.
- A planner that writes or edits a change's proposal or specs. Those are
  the attended session's.
- Approving a plan from the loop's own judgment, or from a coder.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-015` to `coding-loop/FR-018`.

## Impact

- `packages/lagrange_loop`: the watch, the planner role and its flow, the
  plan check, `plan` and `watch` mix tasks, two MCP tools (`plan`,
  `watch status`).
- `packages/gatehouse_openspec`: the change's metadata read through the
  dialect, already its job.

## Consumers

- RESHER: its changes declare `x-autonomy`, and most of wave 1 is
  `human`, so the watch starts only its contained changes; the rest keep
  a person's `run`. Cost: the `plan: ready` marker in its dialect
  mapping. Escape hatch: do not run the watch.
- axonn, Reelsberry. Cost: none until they adopt the package.
