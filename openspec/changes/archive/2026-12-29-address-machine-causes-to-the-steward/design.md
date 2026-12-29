## Context

The runner parks a run on an ask built from the coder's `blocked` record or from its own park reasons; `needs_person` and `missing_machine` go to the person. `retry-a-run-parked-on-a-machine-fault` adds a runner-set `kind` on the ask and the steward's `retry` action keyed on it. The four causes of the evidence are each readable from the slot and the host at the time of the park and again later.

## Decisions

### D1. One module, four checks, one result shape

`Lagrange.Loop.MachineCheck.run(slot, host)` returns `:ok` or `{:fail, kind, evidence}` for the first failing check, in this order: `deps_behind_lock` (the lock hash of `deps` against `mix.lock`, as the slot's own prune reads it), `slot_owner` (the owner of `deps` and `_build` and their first level against the run's account), `disk_floor` (`statvfs` of the slot's filesystem against the host profile's floor), `host_load` (only when the gate ended on its wall time: the one-minute load per core at the end against `load_per_core`). Each evidence line names the value it read and the bound.

### D2. The check runs before a person park, not after

The runner calls `MachineCheck.run/2` where it would build a person-addressed ask. A failure sets `kind` and addresses the ask to the orchestrator; the coder's own text stays in the ask's evidence. A run whose checks pass keeps today's ask. Fail closed: a check that raises counts as passing, so the person still sees the ask.

### D3. Retry when green

The steward's `retry` for these kinds calls the same `MachineCheck.run/2` on the host of the run's loop now (the loop's row, not the host the park was on). Failing: one `waiting` row per pass, no retry, no count. Passing: the retry of `coding-loop/FR-793`, counted by `coding-loop/FR-794`. The runner's slot rebuild of `coding-loop/FR-630` runs before the task when the kind was `deps_behind_lock` or `slot_owner`.

## Risks / Trade-offs

- A real person cause that also shows a machine symptom goes to the steward first; past `per_run` retries it reaches the orchestrator with its item, as `coding-loop/FR-794` says.

## Migration Plan

None; a policy entry lists the new kinds to enable them.

## Open Questions

None.

## Forward review

### Related changes

- `retry-a-run-parked-on-a-machine-fault`: the `kind` field, `retry` action and bounds this draft extends.
- `lift-holds-and-restart-failed-loops-on-their-own`: restarts failed loops on a green host check; this draft retries waiting runs.
- `automate-the-orchestrators-routine-found-on-1123` (`coding-loop/FR-766`): waits the loop clears itself; independent.

### Options

Two-way door: Text matching of the coder's evidence: rejected, the runner can read the state itself.

### Load and time budget

Four reads per person park and per retry candidate: one hash, two `stat` walks of depth 1, one `statvfs`, one load read.

### Complexity

O(1) per check; the owner walk reads two directories to depth 1.

### Resource bounds

Retries stay within `per_run` and `retries_per_day` of `coding-loop/FR-794`; `waiting` rows are one per run per pass.

### Recursion and re-entry

None.

### Failure and degraded mode

A raising check passes (D2), so nothing is hidden from the person.

### Security and tenancy

The checks read the slot and host only.

### Public interface

Four new ask kinds a policy entry may list.

### Observability

The ask's `kind` and evidence line; the steward's `waiting` rows.

### Second and third step

More checks join the list as asks show them (a missing tool, a dead check host); the coder's prompt can drop `missing_machine` once every machine cause is checked.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/blocked.ex:16`,
`packages/lagrange_loop/lib/lagrange/loop/decide.ex:334`,
`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:25`.
