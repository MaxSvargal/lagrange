## Why

See design.md, `## Evidence`. For up to 15 minutes after a landing that changes `mix.lock`, a loop command ends with `Can't continue due to errors on dependencies` or waits on the build lock.

## What Changes

- `coding-loop/FR-12294`: a loop command in a checkout that moved past its build runs on that build, and no step of the watch moves the checkout to another `mix.lock` before its build is made.

## Capabilities

### Modified Capabilities
- `coding-loop`

## Impact

`packages/lagrange_host` (`loop_host` role, `lagrange-mix`), `packages/lagrange_loop` (`Lagrange.Loop.Watch`). Hosts take the script with their next converge.
