## Why

A loop service's unit may set `MIX_BUILD_ROOT` (the RESHER runtime build); every command the runner spawned in a slot inherited it, so all slots compiled into one shared build and evicted each other (MEASURED 2026-12-19 on 178: one `mix gatehouse.step readonly` took 33 min and 37 min CPU, load near 100 on 64 cores). Hotfix `c0faa90e6a` fixed `Lagrange.Loop.TaskGate.guards/2` only (`packages/lagrange_loop/lib/lagrange/loop/task_gate.ex`, see `## Evidence`); the focused tests, landing compile, finish gate, pin raise and deliver steps still inherit `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `LAGRANGE_PATH`.

## Evidence

- MEASURED 2026-12-19 on 178 at `6851f398c3`: `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex` ran `mix gatehouse.step readonly` in each slot with the unit's `MIX_BUILD_ROOT`; 33 min, 37 min CPU, load near 100 on 64 cores. Hotfix `c0faa90e6a` fixed that one call.

## What Changes

- **One helper (`coding-loop/FR-10330`).** `Lagrange.Loop.Spawn` (first named `SlotEnv`) unsets those variables unless the caller names one, reusing the list `Gatehouse.Worktrees.Add.unset/0` already holds; every `System.cmd` of the runner with a `cd:` into a slot or worktree goes through `Spawn.cmd/3`, and a source scan fails when a new one does not.

- **Every child through one spawn helper (`coding-loop/FR-10390`).** The systemic review of 2026-12-19 (slots-env D1, D2, D6, D8; gates D1, D5; runtime-host D1) found 111 spawn sites with no deadline, no kill of the child's descendants and the watch's runtime `LAGRANGE_PATH` and `GIT_*` inherited. `Spawn.cmd/3` and `Spawn.open/3` scrub those variables, take a required deadline, start the child in its own process group (a `bash` job-control wrapper) that is killed on the deadline, on the caller's exit or when the port closes, and cap output. Every `System.cmd`, `Port.open` and `:os.cmd` of `lagrange_loop/lib` moves onto it; the commit guards run as `GATEHOUSE_ACTOR=agent`.

## Non-Goals

- The runner's own runtime build (`Lagrange.Loop.Runtime`, `CodeFollow`), which must keep `MIX_BUILD_ROOT`.

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Spawn` and every spawn site of `lagrange_loop`), `packages/gatehouse` (`Gatehouse.Worktrees.Add.unset/0`, `Gatehouse.StaticCheck.run/3` takes the command).

## Consumers

- Loop hosts whose service unit sets a runtime build: slot commands build in the slot's own `_build`.
  - Cost: a slot compiles once on its own.
  - Escape hatch: a caller names the variable in `env:`.
- The orchestrator and lane agents who run focused tests and gate steps through the runner: they stop evicting each other's builds.
  - Cost: none.
  - Escape hatch: not needed.
- Generic: no product named; any loop host with a runtime build unit.

## Overlap checked

- `start-every-child-mix-of-the-gates-from-one-environment` covers the gate packages' child `mix`, not the loop runner's slot commands. No other open change names `MIX_BUILD_ROOT` in the runner.
