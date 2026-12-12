## Context

The measurements and the ranking are in `proposal.md`, `## Evidence`, and in `docs/measurements/2026.md`, "Where the CPU of loop host 178 goes". This change specifies the two fixes no open change holds: guards that compile (`testing/FR-9162`) and the shim's run here that escapes its caller (`deployment/FR-2638`). The other three proposals point at open changes or at the measurements of task 3.

## Decisions

### D1. A guard runs on the build in place (`testing/FR-9162`)

A guard is a read step over the tree's files. The code that judges is Gatehouse, and any build of the checkout already holds it. Loading those paths without a compile judges a commit with the build's Gatehouse, which is the base's. That is the right judge for a commit hook, and the precommit on the head still runs the tree's own code. With no Gatehouse beam on the path, the guard compiles as today and says so: it never passes without running.

### D2. The run here stays in its caller's cgroup (`deployment/FR-2638`)

The idle `systemd-run --scope` was added to lower the run's priority, but it moves the run out of its caller's unit, so the unit's stop does not reach it. The orphans on 178 are the result. `nice -n 19` keeps a low priority without the escape. This removes the wrong mechanism, where a reaper would be a second one.

## Risks / Trade-offs

- [A guard judges with a stale Gatehouse after a diff to Gatehouse itself] → The precommit on the head runs the tree's code, so the stale judge only affects the commit hook.
- [A run here at nice 19 in a busy unit gets more CPU than the idle weight gave it] → It is admitted under the CPU ceiling of `coding-loop/FR-1919` only, as before.

## Forward review

### Related changes

`seed-each-lane-gate-seat-from-a-warm-build-of-main` and `count-dependency-recompiles-in-every-gate` (approved; proposal 2), `bound-the-schedulers-of-gate-and-test-vms` (approved; the scheduler census), `admit-a-fallback-run-under-a-cpu-ceiling` (draft; its text names the idle scope this change drops), `cut-the-orchestrators-load-found-on-1122` (approved; proposal 5), `run-the-commit-gate-in-an-env-that-is-built` (approved; the hook's env, not the guards' compile).

### Options

Two-way door: a guard flag and two lines of the shim. Reverting either restores today's behaviour.

### Load and time budget

MEASURED baseline: guards 4.5 cores on 178, one `readonly` 1,060 CPU s in 809 s. Target: under 0.5 cores, a guard under 30 s.

### Complexity

O(changed files) per guard; no new process.

### Resource bounds

No new process, file or unit.

### Recursion and re-entry

A guard runs no gate; the shim's run here runs the caller's one command.

### Failure and degraded mode

No built Gatehouse: the guard compiles as today and prints its count line. No `nice`: the run starts as today's fallback without it.

### Security and tenancy

n/a: the same accounts and units as today.

### Public interface

The guard's count line `gatehouse.step NAME: compiled N files in S s before the guard`.

### Observability

The count line, and the sampler of `docs/measurements/2026.md` rerun by task 4.2.

### Second and third step

Proposal 4 (one lane-gate ask per tree and spec, without ssh to the host itself) and proposal 5 (the watch and steward), after the measurements of tasks 3.1 and 3.2.
