## Why

Landing trains are judged by the affected selection (`testing/FR-1374`, `Gatehouse.Tests.Affected.select/3`, `lagrange@e54eca443:packages/gatehouse/lib/gatehouse/tests/affected.ex:41`): a test file runs when its closure holds a changed file. A whole-tree check is a test that reads every file of a tree, not a file it names. `Lagrange.Loop.AsyncModulesTest` reads every `*_test.exs` under its directory (`lagrange@e54eca443:packages/lagrange_loop/test/async_modules_test.exs:17`) and fails when a module that touches node-wide state runs async (`lagrange@e54eca443:packages/lagrange_loop/test/async_modules_test.exs:30`).

On 2026-11-28 train143 went red on that check, flagging `lagrange/loop/heal_diverged_base_test.exs` (`/home/dev2/orch/prepush-train143-1128.log` lines 1306 to 1330, read only). That file was already on main: lane lgready-1128 added it in 20b37eb1c (it is `async: true` and calls `capture_io(:stderr`, `lagrange@e54eca443:packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs:3`, `:60`), and its own runs selected 333 and 112 of 2093 files without the check. So the red that belonged to the lane's landing was charged to a later train whose entries never touched the file, and main carries it now.

The closure of a wildcard literal is expanded when the test file is scanned (`lagrange@e54eca443:packages/gatehouse/lib/gatehouse/tests/closure.ex:893`), and scans are cached beside the pass store (`lagrange@e54eca443:packages/gatehouse/lib/gatehouse/tests/affected.ex:406`); a file added after the scan is likely not in the cached closure (not proven; task 1.1 checks it first).

Open drafts and approved changes checked first: `select-only-the-tests-that-use-a-config-data-file-or-support-module` (approved, `testing/FR-1592` to `FR-1594`) narrows what a config or support file selects; it adds no always-run set. `fill-a-check-hosts-idle-capacity-at-low-weight` (approved) and the nightly whole proof find such a red only after it landed. `end-a-lane-precommit-when-its-changed-tests-end` (approved, `testing/FR-1591`) narrows a lane precommit further. None runs a whole-tree check on every landing.

## What Changes

- **`testing/FR-1611`: whole-tree checks run on every train and on every lane precommit.** A test file is a whole-tree check when it carries `@moduletag :tree_check`, or when its closure holds a wildcard literal over a test or source tree. Every affected selection adds the whole-tree checks of each app the diff touches, with the cause `tree check`, whatever the closure selects; and a test file added or removed under a wildcard a test reads selects that test. The `:tree_check` tag is put on `AsyncModulesTest` and every other test the scan finds.

## Non-Goals

- Fixing `heal_diverged_base_test.exs` (a base red on main; the lane that owns `heal-a-diverged-loop-base` fixes it).
- Running the whole suite on every train.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1611`, beside `testing/FR-1374` and `testing/FR-1504`.

## Consumers

- `packages/gatehouse/lib/gatehouse/tests/affected.ex`: every `precommit-step:affected`, lane precommit and train prepush of every repository on the gatehouse tooling.
  Cost: the whole-tree checks of the touched apps run on each selection; they read files only (AsyncModulesTest ran in 9.4 s on 178 in train143).
  Escape hatch: `tests: [tree_checks: false]` in the settings keeps today's selection.
- `packages/lagrange_loop/test/async_modules_test.exs`: the check that gains the tag.
  Cost: one `@moduletag` line.
  Escape hatch: none needed; the tag changes only when the file is selected.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Train reds on a whole-tree check flagging a file already on main | 1 (train143, 2026-11-28) | 0 |

## Impact

- `packages/gatehouse/lib/gatehouse/tests/affected.ex`, `packages/gatehouse/lib/gatehouse/tests/closure.ex`, `packages/gatehouse/lib/gatehouse/tests/settings.ex`, `packages/lagrange_loop/test/async_modules_test.exs`.
