## Why

On 2026-11-30 the hotfix `realllm-1130` went red at 17:12:21Z on a fault
that a precommit finds without running a test. Its commit `0e4845f1ad`
(16:08:37Z) removed the rehearsal tests of
`packages/lagrange_loop/test/lagrange/loop/pinned_inputs_test.exs` and
left two private helpers unused; `016cd9acc1` (17:13:46Z) deleted them,
15 lines, nothing else (the red time is from the train queue's events
log on dev2, as quoted in the orchestrator's brief of 2026-12-01). An
unused function in a test file is a compile warning, and the platform
already has the step that fails on it:

- `boundary.packages` of `precommit` loads the test files of each package
  the diff changes with `mix test --warnings-as-errors --dry-run`
  (`verification/FR-1173`, its task 6.2 done; `ops/lib/gates.ex:716-718`), against
  the base the tree left (`ops/lib/diff_scope.ex:18-19`). `format` is in
  `precommit` too (`ops/lib/gates.ex:585`), and its cheap tier runs first
  (`ops/lib/gates.ex:75-90`, `testing/FR-1292`).

The hotfix check does not run it. The draft
`gate-a-hotfix-on-its-precommit-and-alert-a-red-main` checks the merged
tree with `step:affected` only (`deployment/FR-1683`, its design D1),
although the owner's question that started it was whether the precommit
is cheap. On the check host that route is
`mix gatehouse.heavy -- mix gatehouse.step affected --all`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1542`):
it takes a heavy seat, and the `affected` step needs `compile` and the
build writers but not `boundary.packages` or `format`
(`ops/lib/gates.ex:953-954`). A warning in a test file the selection
does not run, or a file the formatter would change, passes that check and
turns the full prepush of main red after the landing. When the selection
does run the file, as on 11-30, the red comes only after a heavy seat and
a test run, for a fault a light seat finds in its first steps.

## What Changes

- **The merged tree's precommit comes first (`deployment/FR-1932`).** The
  hotfix check runs `lagrange-lane-gate REPO precommit --wait
  --commit=TIP` on the merged tree before `step:affected`, through the
  same retry loop. A red precommit is a red check: nothing lands, no test
  run starts, and `HOTFIX-RED NAME STEPS -` names its failed steps. A green
  precommit hands over to `step:affected` as `deployment/FR-1683` says.

## Overlap with other changes

- `gate-a-hotfix-on-its-precommit-and-alert-a-red-main` (draft,
  `deployment/FR-1683`): this change adds one gate call before the
  check that change defines and depends on it. Its `deployment/FR-1683/S1`
  lists the gate calls of a green hotfix; with this change the list starts
  with `precommit`. A reviewer may fold this requirement into that draft
  before either is approved; the two stay separate here so the 11-30
  evidence is reviewed on its own.
- `catch-on-commit-what-the-push-catches` (approved, `verification/FR-1173`,
  task 6.2 done): the step that loads test files. Reused as is.
- `run-a-gates-cheap-tier-first` (approved, `testing/FR-1292`, its code
  at `packages/gatehouse/lib/gatehouse/gates.ex:47`): the precommit's
  cheap steps run first; a `format` red ends the run early.
- `repair-a-red-hotfix-in-a-repair-lane` (draft, `coding-loop/FR-1973` to
  `FR-1975`): it repairs the reds that still get through; with this change
  a compile warning in a test file reaches it from a light seat.
- `bound-a-gate-runs-connections-by-its-cluster` (approved, not built,
  `testing/FR-1525`, `deployment/FR-581`): the other 11-30 cause, the
  connection limit of the check host, is that change's; nothing here.

## Non-Goals

- A check on the orchestrator's host before the hotfix is queued: no
  build or test runs on 130 or on the owner's Mac; the check host runs it.
- Changing what `precommit` or `step:affected` run.
- A route switch by environment variable; the order is fixed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1932`.

## Impact

- `lagrange_host`: the hotfix verb of
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`
  calls the gate once more per check; one new sandbox test file.
- The check host: one light precommit seat per hotfix check; a red there
  saves the heavy seat and the test run.

## Metric

Hotfix reds whose failed steps are precommit steps but were found by
`step:affected` or the prove: 1 on 2026-11-30 (`realllm-1130` at
17:12:21Z). Target 0 after task 1.1: each such red names `precommit`'s
steps in its `HOTFIX-RED` line, counted from the train queue's events log.
