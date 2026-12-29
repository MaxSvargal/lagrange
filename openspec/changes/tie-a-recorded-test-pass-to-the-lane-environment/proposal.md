## Why

A recorded test pass excuses the same test in another runtime
environment, where it can fail. On 2026-11-09 a loop agent found a
test that passed under bash and failed under dash: its
`refute output =~ "ran"` matched the dash `$0` path, which contains
"lagrange". The `affected` step of `mix precommit` skipped it on the
Mac because the lane's earlier pass had the same key.

The key hashes files only. From the code:

- `Gatehouse.Tests.Closure.keys_in/3`
  (`packages/gatehouse/lib/gatehouse/tests/closure.ex`) makes a sha256
  over each closure path and that file's content hash in the module
  mode, and over the code a test reaches in the node mode.
- `build/2` adds one more entry, `.gatehouse.exs tests:`, which holds
  `settings.digest`, the evaluated `tests:` section.
- Nothing about the machine is in the key: not the `sh` the PATH
  finds, not the OTP or Elixir version, not the OS.
- A pass is an empty file named by the key under the git common
  directory (`Gatehouse.Tests.Store.record/2`, `passed?/2`), shared by
  every worktree and clone seat of the repository. `Recorder` writes
  it; `Closure.unpassed_in/3` and `Affected` read it.
- The keys are computed by the planning process
  (`Affected.selection/3`, written to the run file) and recorded by the
  test child. `ops/lib/lanes.ex` (`dash_sh/0`) puts a dash `sh` first
  on PATH for the child only, so the planner and the child can already
  disagree about the environment.

## What Changes

- A test's key also holds an environment fingerprint, as one more
  global entry beside `.gatehouse.exs tests:`, in both closure modes
  (`testing/FR-1179`).
- The fingerprint is computed from the environment the test will run
  in, not the planner's own, so a lane that runs under dash is keyed
  as dash (`testing/FR-1180`).
- Existing passes become misses once and are re-recorded.

## Non-Goals

- A per-test choice of which environment facts matter. One fingerprint
  keys every test.
- Making tests shell-independent. That is each test's fix.
- Hashing environment variables other than `PATH`'s `sh`. A suite does
  not see the caller's gate variables (`testing/FR-1404`), and which
  settings change a verdict is `gates/FR-040`'s to say.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1179` and `testing/FR-1180`.

## Impact

- `gatehouse`: `Gatehouse.Tests.Closure` (the global entry),
  `Gatehouse.Tests.Affected.selection/3` and
  `Gatehouse.Tests.Lanes` (pass the lane env to the key).
- `ops`: `ops/lib/lanes.ex` supplies its lane env to the planner.
- Cost: one full re-run of every test after landing, and again per
  machine class (Mac, dash lane, server).
