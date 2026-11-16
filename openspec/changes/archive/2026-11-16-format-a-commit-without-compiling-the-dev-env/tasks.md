## 1. Find the compile

- [x] 1.1 In a fresh worktree whose `_build/dev` was cloned from a
  warm one, run `mix format` on one staged file with `MIX_DEBUG=1` and
  record in this change's proposal, as `MEASURED <date>`, what it
  compiles and why the clone does not satisfy it, with the wall time.
  Verify: the proposal names the dependency or stamp that forces the
  compile. {no-behavior: a measurement; no logic}
  Verified: proposal, "Cause", MEASURED 2026-11-12: the
  `Phoenix.LiveView.HTMLFormatter` plugin makes `mix format` compile
  every path dependency (91.7 s), and the cloned manifests record the
  warm checkout's absolute project directory.

## 2. The hook compiles nothing

- [x] 2.1 Write a test first in `packages/gatehouse/test` that runs
  the hook in a fixture repository whose dev `_build` is absent and
  asserts `mix format` starts no compile (the fixture's `mix` stub
  records `compile` and fails the test on it). Then change the hook by
  the cause found in 1.1. Verify the test green and, with the fix
  reverted, red. Oracle: a hook that formats after a `mix compile`
  passes the format assertions and fails the no-compile one.
  Verified: `cd packages/gatehouse && mix test
  test/gatehouse/githooks_pre_commit_test.exs
  test/gatehouse/commit_msg_repair_test.exs` 12 of 12; on the hook
  before the change the three new tests failed (the fixture's path
  dependency compiled into `_build/dev`, or the commit was refused) and
  FR-1101/S1 failed on the recorded call. The `compile` is internal to
  `mix format`, so the stub cannot see it; the tests assert no `_build`
  appears instead.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- `mix format --no-compile $clean` became `mix format $clean`
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "with no dev build the hook formats a staged file and compiles nothing"
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- `mix format --no-compile --check-formatted` on a partly staged file became `mix format --check-formatted`
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "with no dev build the hook checks a partly staged file and compiles nothing"
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- the "Formatter plugin ... cannot be found" branch refused with `pre_commit.format_failed` (the hook before the change)
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs -- "a file the hook cannot format without a compile is committed as it is and named"
- [x] 2.2 In a fresh lane worktree with a cloned `_build/dev`, commit
  one staged `.ex` file and record the hook's wall time as `MEASURED`;
  it stays under one minute. {no-behavior: a measurement}
  Verified: proposal, "After the fix", MEASURED 2026-11-15: the hook on
  one staged `.ex` file in the `hook-format-inputs` lane worktree took a
  median 1.83 s over five runs, under one minute, and compiled nothing;
  `docs/agents/measurements.md`, "The formatting hook".

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec
  validate format-a-commit-without-compiling-the-dev-env --strict`.
  Verify each exits 0. {no-behavior: gate runs; no logic}
  Verified 2026-11-15: `mix precommit` green on this tree,
  `MIX_ENV=test mix gatehouse.openspec.check` "openspec: clean" and
  `openspec validate format-a-commit-without-compiling-the-dev-env
  --strict` valid, each exit 0.
