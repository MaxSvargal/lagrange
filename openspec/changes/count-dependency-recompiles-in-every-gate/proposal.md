## Why

The owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's proposals to bring a precommit on loop host 217 to 5 to 10 minutes by performance work.
Until Lagrange 92362cdaa6 every gate snapshot on Linux lost its mtimes, and Mix recompiled 30 to 64 dependency apps
before any step ran. The step table never showed it: the time sat before the first row, so weeks of slow gates were
read as slow steps (`## Evidence`). Nothing will show the next copy or cache fault that does the same.

## Evidence

- 92362cdaa6's message: on 217 `deps/ash` had mtime 17:18 against 13:08 with the same content, and Mix recompiled 30
  to 64 dependency apps before any precommit step.
- `~/loops/_loop/gates/` on loop@217, read 2026-12-07: up to 71 `==> APP` compile headers before the step table in
  one precommit log (`83262fa7-precommit-df2c364.log`, 2026-12-06 11:00; 69 in `fbffefd9-precommit-966c732.log`, 68
  in `dbe366a8-precommit-12fb971.log`). In `57f8f11d-precommit-6d8d2c9.log` they include hex dependencies
  (`mix_audit`, `phoenix_ecto`, `hammer`, `spark`) beside path packages (`gatehouse_openspec`).
- The step table's `compile` row times only the gate's own `mix compile` step: `compile ok 0.1` in
  `fd0383a1-precommit-cebc92f.log`, a run whose log opens with dependency compiles.

## Open changes matched

- `rebuild-a-stale-dependent-on-the-gate-host` (draft): a build older than its sources that is not rebuilt. The
  opposite fault (a build rebuilt with no change); not extended, cited.
- `clone-every-gate-tree-through-one-function` (draft): writes the stamp this change reads; a dependency.
- `record-each-gate-runs-memory-peak-and-cpu-seconds` (approved) and `record-each-gate-steps-cpu-time` (draft):
  per-run and per-step cost; neither counts the time before the first step.
- `seed-each-packages-dependency-build-into-a-slot`, `share-one-read-only-dependency-build-across-slots` and
  `seed-every-env-a-slot-compiles` (approved): which warm build a slot gets; this change shows when one is lost.

## What Changes

- **`testing/FR-2053`: the step table opens with a `deps compile` row.** It gives the apps whose build the gate's VM
  wrote before its first step and the seconds from the VM's start to the first step, and its `gate_step` event
  carries both and the app names.
- **`testing/FR-2054`: a cloned build of an unchanged lock that recompiles a dependency is a finding.** On a `_build`
  whose clone stamp's lock hash equals the tree's `mix.lock`, any app from `deps/` compiled before the first step makes
  the row `warned` against a ceiling of 0, naming the apps and the stamp's source. The verdict is not blocked: the
  coder's diff did not cause it.

## Non-Goals

- Fixing a cause: 92362cdaa6 fixed this one; the row and the finding show the next.
- Path packages of the repository: they recompile when their sources change, so they are counted but never a finding.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-2053` and `testing/FR-2054`.

## Metric

- `gates_recompiling_dependencies_on_a_cloned_build`: gates per day on 217 whose `deps compile` row is `warned`.
  Before 92362cdaa6: every snapshot gate (up to 71 compile headers per log). Target: 0, held.

## Impact

- `packages/gatehouse`: `Gatehouse.Gates` (the first row and its event), a reader of build manifests and the clone
  stamp; `test/gatehouse/gates_deps_compile_test.exs`.

## Consumers

- Every gate of every product run through `packages/gatehouse/lib/gatehouse/gates.ex`: one more row at the top of the
  step table.
  - Cost: a stat of each app directory under `_build/<env>/lib` at gate start.
  - Escape hatch: none needed; the row never blocks.
- The loop's and orchestrator's readers of `gate_step` events (the weekly report): one more step name.
