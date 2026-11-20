## Why

Two gate holes were found on 2026-11-19. Rows 6 and 8 of the overlap
table in `fix-three-loop-host-silences-found-on-1119` hold the search
record for all eight gaps of that day; this change takes these two.

- **Main took a tree every lane then fails on.** `main` at `b335cd8f8`
  holds `FR-1378` and `FR-1379` claimed by both `catch-landing-failures`
  and `rerun-only-load-sensitive-steps-on-overload`, and two drafts with
  ticked tasks (`let-idle-production-apps-sleep`,
  `wait-for-room-instead-of-rolling-back`, brought in by merge
  `c6291cbc9`). Every lane's `mix gatehouse.openspec.ids` and
  `mix openspec.check` now fail on findings that are not its own. Under
  `testing/FR-1190` (approved `stabilize-the-loop-and-main-gate`) the
  `pre-push` hook (`packages/gatehouse/priv/githooks/pre-push:32`) reads
  the recorded prepush pass of a main push and runs no check, so a pass recorded or imported for that tree is the
  only guard. How these findings passed is not known yet; task 1.1 finds
  the path. The findings themselves are fixed by lane
  `hosting-base-findings`, not here.
- **The gatehouse suite reads the caller's base.** `Gatehouse.Base`
  (`packages/gatehouse/lib/gatehouse/base.ex:27`) reads `GATEHOUSE_BASE` at
  call time, and no test helper clears it. In
  `packages/gatehouse`, `mix test test/mix/tasks/gatehouse_run_test.exs`
  passes 6 of 7 with `GATEHOUSE_BASE` set to `origin/main` (the readonly
  step reports "the base <sha> is no commit HEAD shares here") and 7 of 7
  without it, as reported to this lane on 2026-11-19. The lane protocol
  exports `GATEHOUSE_BASE` for its gates, so a hand-back's suites fail on
  the caller's environment, not on the code.

## What Changes

- A push that updates `main` runs the id and status checks over the
  pushed commit's own `openspec/` tree after the recorded pass is read,
  whatever pass is recorded or imported, and fails on any finding
  (`testing/FR-1403`). The landing pushes through the hook, so it refuses
  such a tree too.
- Every suite that attaches `Gatehouse.Tests.Recorder` first clears the
  caller's gate and loop variables, keeping a named list of the variables
  the gate itself hands its suites (`testing/FR-1404`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `testing/FR-1403`.
- `test-isolation`: adds `testing/FR-1404`.

## Impact

- Apps: gatehouse (`packages/gatehouse/priv/githooks/pre-push`,
  `Gatehouse.Tests.Recorder`, a new `Gatehouse.Tests.CallerEnv`) and
  gatehouse_openspec (`Gatehouse.OpenSpec.Ids`,
  `Gatehouse.OpenSpec.Status`, `Gatehouse.OpenSpec.Tree` and a new
  `mix gatehouse.openspec.tree_check`).
- Depends on `stabilize-the-loop-and-main-gate`, whose `testing/FR-1190`
  hook this change extends; `testing/FR-1190`'s text stands, and the new
  check runs after it.
- A main push gains one tree read and two whole-tree checks, a few
  seconds; task 2.1 measures it.

## Metric

After the deploy: no commit of `main` fails `mix gatehouse.openspec.ids`
or `mix gatehouse.openspec.status` on its own tree, and a lane's
hand-back run with `GATEHOUSE_BASE` exported reports the same failures as
one without.
