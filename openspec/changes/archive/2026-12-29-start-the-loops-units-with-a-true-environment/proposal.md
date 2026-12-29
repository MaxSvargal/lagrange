## Why

See design.md, `## Evidence`. Every run the RESHER loop started failed in phase `boot`, because its unit held `LAGRANGE_PATH` set to the empty text.

## What Changes

- `coding-loop/FR-12292`: a unit the loop starts has a variable only when its caller has a non-empty value of it, and the platform's readers take an empty value as none.

## Capabilities

### Modified Capabilities
- `coding-loop`

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Watch`), `packages/gatehouse` (`Gatehouse.Child`, `Gatehouse.HeavyRun.Queue.Runner`), `packages/lagrange_resource` (`Lagrange.Env`).
