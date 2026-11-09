## Context

`Gatehouse.Gates.run/2` starts a step once the steps it `needs` and the step listed before it (`after`, unless `after: []`) have finished, and runs ready steps side by side (`testing/FR-072`). `run-the-gate-steps-beside-the-suites` (`testing/FR-1115`) made `affected` wait only on `compile` and the build writers. The static steps still wait on each other in list order.

## Decisions

D1. One table gives each static step a class (`Ops.Gates.classes/0`), written as data. Alternative: set `after: []` on each step where it is declared, as `shellcheck` does. Rejected: a new step would stay in the chain without anyone choosing, and the next reader could not see which steps are free. The test makes a missing class a failure.

D2. Classes. `:reads` steps read sources, `git` or `_build` of the root and write nothing shared; each other step's output is not their input, so they need `compile` and nothing else (`testing/FR-939`). `:writes` steps write a package's `_build`, `deps` or a file under the tree (`compile`, `packages compile alone`, `boundary.packages`, `gettext`, `ash_codegen`), may rewrite a snapshot (`package_surface`), or fill the source scan cache another step reads (`complexity` reads the scan `package_surface` fills); they keep the chain order, and the four that `affected` waits for keep the edges of `testing/FR-1115`. `:alone` is `layers` and `format`: `compile_connected` changes the working directory, `MIX_BUILD_PATH` and the Mix project stack of the one VM that every in-VM step shares, so a step reading `File.cwd!` or `Mix.Project.config/0` beside it would read the wrong project; `mix format` does the same for each `subdirectories:` entry of `.formatter.exs`, and a `mix precommit` that ran it beside `quarantine` failed with "Could not find a file to format" for the changed paths it was given. It runs first, right after `compile`, one `:alone` step at a time; every other static step waits for them.

D3. `fan_out/1` gives a `:reads` step `needs: [compile]` and `after:` the `:alone` steps, so it holds back no later step; a `:writes` step waits for the previous `:writes` step and the `:alone` steps; an `:alone` step waits for `compile` and the `:alone` steps before it. Both gates use it, so `precommit` fans out too. A `:reads` step that already had `after: []` is unchanged.

D4. `package_repeat` does not start per package. It reruns a changed package's suite under three seeds in that package's `_build/test`, the same build `affected`'s lane for that package compiles and tests in; two `mix test` runs in one build directory race on the compile lock and the manifest. `affected` is one step with one result, so no per-package pass exists to wait for without a new event stream. And `affected` already fills the lane slots, so a repeat started early only queues for the same slots (`testing/FR-903`). The edge stays: `package_repeat` waits for `affected` and every static step.

D5. CPU-heavy `:reads` steps over 12 s in the gate's own VM (`source_rules`, `openspec.check`) take `slot: "step"` in `prepush`, as `ansible_lint` and `shellcheck` do, so the overlap stays inside the lane slots and machine seats. `sobelow` takes slots itself per project and is not held. Fast steps are not held, since a seat wait costs more than they run.

## Edges that stay

| Step | Waits for | Reason |
|---|---|---|
| `:reads` step | `compile`, the `:alone` steps | the root build it reads |
| `:writes` step | the previous `:writes` step, unless `after: []`, and the `:alone` steps | one writer at a time on the shared build |
| `layers`, `format` | `compile`, the `:alone` step before | they change the VM's process state, so nothing else runs beside them |
| `affected` | `compile`, `packages compile alone`, `boundary.packages`, `gettext`, `ash_codegen` | `testing/FR-1115` |
| `package_repeat` | every static step, `affected` | D4 |

## Principle XI reuse record

Candidates: `Gatehouse.Gates.run/2` (reused unchanged), `Step.after` and `Step.needs` (the whole mechanism), `beside_suites/1` and `@slotted` (extended by two names). Nothing new is extracted.

D6. `complexity` is a `:writes` step and stays after `package_surface`. A first `mix precommit --all` with `complexity` as `:reads` failed the memory ratchet: both steps ran at once, `complexity` built the scan itself and its peak read 230 MB against a baseline of 7 MB (`verification/FR-905`); the next run passed. The peak counts the step that fills the shared `Gatehouse.SourceCache`, so the order of the two decides who is billed. Raising the baseline is not an option.

## Risks

A `:reads` step that in fact writes would race. The table is the one place to move it. A `compile` failure now blocks every read-only step instead of letting them fail on their own; they needed the build anyway. Overlapping in-VM steps raises the gate VM's peak memory; each step keeps its heap cap.

## Measurements

`mix precommit --all` on the author's Mac, once before and once after (tasks 3.1). `mix prepush`: UNMEASURED until the loop host run.

## Correction, 2026-11-08

The first cut let a `reads` step run beside the writers. On the Mac, three readers then failed at random. `deps.unlock` read the lock of `lagrange_storage`, because a writer had pushed that project onto the stack through `Mix.Project.in_project`. `described_actions` and `package_surface` named actions as gone while the build was being rewritten. Each passed when run alone. A reader now waits for the writers as well, and the readers still run side by side with each other.
