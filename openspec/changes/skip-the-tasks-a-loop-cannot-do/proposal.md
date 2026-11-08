## Why

A server loop handed its coder tasks it could never do and spent about 40
minutes on them: tasks marked `(attended, {person: machine})` (they need the
signed-in CLI on a person's machine) and a task that begins "After `<change>`
lands ..." while that change was still open. The picker skips only
`{operator: ...}` tasks.

## What Changes

- **The picker skips what a loop cannot do (`coding-loop/FR-235`).** An open
  task whose text marks it attended (`{person: ...}` or `(attended`), or
  names a change that "lands" or "has landed" as its precondition while that
  change is still under `openspec/changes/`, gets no run. The loop records a
  `skipped` event with the reason and goes on to the next task. A change with
  a skipped task ends `waiting`, never lands, and holds its dependents.
- `mix lagrange.loop status` lists each skipped task once, with its reason.

## Non-Goals

- Queueing these tasks for a person: `batch-the-tasks-that-need-a-signed-in-cli`
  owns the person queue.
- Reading prose beyond the two phrasings; a task that names its blocker
  otherwise still parks through `coding-loop/FR-234`.

## Risks and decided questions

- Risk: a task quotes "after `x` lands" without depending on it. It is
  skipped with its reason in `status`; the person rewrites the line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-235`.

## Impact

- `packages/lagrange_loop`: `Tasks` (`pick/2`), `Runner` (`skip`), `Status`.
