## Why

`run-the-read-only-gate-steps-side-by-side` made every read-only step wait for the build writers, because three readers failed at random (its Correction, 2026-11-08). That wait costs wall time. The cause was not in the writers. A sampler of the gate VM's Mix project and working directory, with the stack of every process inside `Mix.Project.in_project` or `Mix.Dep.in_dependency`, named one step in five full runs: `deps.unlock`, classed `:reads`. `mix deps.unlock --check-unused` loads every dependency, and `Mix.Dep.Loader` enters each path dependency (`in_dependency`, which calls `in_project`) in the gate's own VM, so every other step ran for a moment inside another package's project and directory. A search for the text `in_project` cannot find that: the call sits in Mix.

## What Changes

- `deps.unlock` runs `mix deps.unlock --check-unused` as an OS process (`Gatehouse.Steps`; `Ops.Gates` uses that step instead of its own copy).
- A `:reads` step waits for `compile` and the `:alone` steps only, not for the `:writes` steps (`fan_out/1`).
- `Ops.Gates.Guard` samples the VM's Mix project and working directory during every `precommit` and `prepush`, outside the `:alone` steps, and fails the run naming the states it saw if either moved. It replaces a text scan for `in_project`.

## Non-Goals

- Changing what any step checks, the step order, the exit code or `_build/prepush.passed`.
- Moving `package_surface`, `signal_listeners`, `pubsub_check` or `ash_codegen` to subprocesses: none was seen to enter another project in five sampled runs on warm builds. The guard fails a later run that does.

## Impact

- `packages/gatehouse/lib/gatehouse/steps.ex`, `ops/lib/gates.ex`, `ops/lib/gates/guard.ex`.
- Tests: `ops/test/gates/gate_guard_test.exs`, `ops/test/gates/read_only_beside_test.exs`.
- `mix precommit --all`, warm builds: 76 to 108 s with readers after writers, 49 to 72 s beside them.
