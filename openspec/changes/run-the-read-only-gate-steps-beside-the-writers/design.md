## Context

`Mix.Project.in_project/4` changes the working directory and pushes onto the Mix project stack of the one VM that every in-VM step shares. A reader beside it sees another project's `Mix.Project.config/0`, lock and `File.cwd!`.

## Decisions

D1. The wait on writers goes; the wait on `:alone` steps stays. Alternative: run every writer as a subprocess. Rejected: the writers already are, or never leave the root project, so there is nothing to move and a subprocess would add start-up cost for no isolation.

D2. A runtime guard, `Ops.Gates.Guard`, replaces a scan of the sources. `gate wrap/2` starts a sampler that reads `Mix.Project.get/0` and `File.cwd!/0` every 2 ms; the `:alone` steps (`layers`, `format`) bump a counter while they run and the sampler ignores those moments; any other change is kept, and the run fails after the steps with the states seen. A scan for `in_project` misses `Mix.Task.run("compile")`, `deps.loadpaths` and any task that loads dependencies, since `in_project` is called inside Mix.

D3. Cause of the first cut's failures. Proof of the race: `ops/test/gates/gate_guard_test.exs` runs `Mix.Project.in_project` in one process while another loops on `Mix.Project.config()[:app]` and `File.cwd!/0`; the reader sees a second project and directory, and the guard records the state. Proof of the culprit: with the guard installed and readers beside writers, five runs failed the guard each time (an `ops` project and then every `packages/*` project, in turn) until `deps.unlock` ran as a subprocess; a stack sampler named `deps.unlock` as the only process inside `in_dependency`. Four runs after the move passed the guard. `Ops.Gates` carried its own copy of the step, so the first attempt to fix `Gatehouse.Steps` alone changed nothing; the guard showed it. The coordinator's lines such as `[package_surface] ==> gatehouse_openspec` come from tasks that compile a project that is out of date (cold builds); on warm builds the sampler saw none of `package_surface`, `signal_listeners`, `pubsub_check` or `ash_codegen` enter another project, and some of those lines are the output of a `mix` subprocess (`boundary.packages`). UNVERIFIED on cold builds. The guard is what would fail such a run.

D4. `@every` in the guard module broke `package_surface` (`surface.baseline: option every no longer holds`), so the interval is inlined.

## Risks

A step that changes only the build the root project loads, not the project or directory, is not seen by the guard. A sampler at 2 ms can miss a shorter window.
