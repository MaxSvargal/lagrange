## Context

See proposal.md, Why. `Gatehouse.Worktrees.Add` already holds the list of Mix variables a worktree must not inherit; the runner spawned its slot commands without applying it.

## Evidence

- MEASURED 2026-12-19 on 178 at `6851f398c3`: `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex` ran `mix gatehouse.step readonly` in each slot with the unit's `MIX_BUILD_ROOT`; 33 min, 37 min CPU, load near 100 on 64 cores.

## Decisions

- **D1. One wrapper over `System.cmd/3`.** `Lagrange.Loop.SlotEnv.cmd/3` adds the unset entries to the caller's `env`, skipping a variable the caller names, so a slot-own `MIX_DEPS_PATH` survives.
- **D2. A source scan holds the rule.** A test greps `lagrange_loop/lib` for a `System.cmd` with a `cd:` and fails unless it is `SlotEnv.cmd`; only the runtime's own build modules (`Runtime`, `CodeFollow`), the slot owner scans and the service's own directory are exempt.

## Forward review

### Related changes

- `start-every-child-mix-of-the-gates-from-one-environment` (`gates/FR-078`): the same idea for the gate packages' child `mix`; this change is the loop runner's side and reuses `Gatehouse.Worktrees.Add`'s list.

### Options

Two-way door: the helper and the scan can be removed; slot commands then inherit the service env as before.

### Load and time budget

One list append per spawned command; the scan reads `lagrange_loop/lib` once per test run.

### Complexity

One module of two functions, one public accessor in gatehouse.

### Resource bounds

None: no data is read or kept.

### Recursion and re-entry

None.

### Failure and degraded mode

A variable that is not set stays unset; a command that needs the runtime build names it in `env`.

### Security and tenancy

No credential is read or passed; only build variables are unset.

### Public interface

New `Lagrange.Loop.SlotEnv.env/1` and `cmd/3` (internal tier); new `Gatehouse.Worktrees.Add.unset/0`.

### Observability

None needed: a slot that builds in the runtime build shows as one shared `_build` and the load of the step.

### Second and third step

Move the gate packages' child `mix` sites onto one module (`start-every-child-mix-of-the-gates-from-one-environment`).
