## Why

A flow's verification bound is terminal: spending it fails the run with
`:verification_exhausted` (`declaration.ex:114`). A coding loop needs the
opposite for a task whose repairs ran out: wait on a person with the last
verdict, keep the coder's session, and let the change's other tasks go on
(`run-a-change-through-a-coding-loop`, `coding-loop/FR-004`). It comes
before the loop because the loop's flow declares it, and after
`split-the-flow-runtime-from-agent-words`, which reworks the same flow
declaration.

## What Changes

- A flow may declare `on_bound: :park`. A spent bound then opens a gate on
  the failing step that carries the last verdict, and deciding the gate
  resumes the step with a fresh bound.
- A flow without the declaration fails as before.

## Non-Goals

- Changing the default. axonn's build pipeline keeps failing on a spent
  bound.
- A new expiry rule. The flow's gate kinds already decide it
  (`expires?: false`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-561` (park on a spent verification bound).

## Impact

- `packages/lagrange_engine`: the flow option and the bound's handling.

## Consumers

- `lagrange_loop` (`run-a-change-through-a-coding-loop`): its coder steps
  park. Cost: none.
- axonn: unchanged; it may opt in. Cost: none.
- RESHER, Reelsberry: their flows are model-free and keep the default.
  Cost: none.
