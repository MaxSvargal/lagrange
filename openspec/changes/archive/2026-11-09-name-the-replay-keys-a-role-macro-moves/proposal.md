## Why

A stage's replay key holds an md5 of the compiled role module
(`engine/FR-404`). Commit 63dd21fea changed the body of
`Lagrange.Engine.Roles.Method.__using__`, which moved the beam of every
product module that uses it and so every product's recorded golden set,
with no line in the engine CHANGELOG. Products found it as failing replay
tests.

## What Changes

- **A new precommit step `replay_keys`.** When the diff changes a `quote`
  inside a `defmacro` of a module under `packages/lagrange_engine/lib` and
  the package's CHANGELOG gains no line naming replay keys, the step names
  the file and module and the line to add. It blocks an agent and reports
  to a person, like the other diff checks.

## Non-Goals

- Any change to the replay key (`engine/FR-404` stays).
- Detecting a change in a function the macro calls.

## Capabilities

### Modified Capabilities

- `engine`: one requirement is added, `engine/FR-605`.

## Impact

- `Ops.ReplayKeys` and its step in `Ops.Gates`; the engine CHANGELOG gains
  the line for 63dd21fea.
