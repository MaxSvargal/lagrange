## Why

Lagrange prepush 1126h on the 217 check host (2026-11-26) reran six
tests alone after they failed under load; each passed alone three
times. Each costs three boots of alone reruns per prepush that hits it,
and the cause sits in the test or in a shared name, not in the behavior
it grades:

- `packages/gatehouse/test/gatehouse/gates_budget_test.exs:31` matches
  the measured duration against `0\.[12] s`; a loaded node takes longer
  and the step is still over its budget.
- `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs:114`
  globs every `loop-preflight-<os pid>-*` directory in the shared tmp
  dir, so another module's preflight in the same VM shows up as a
  leftover.
- `ops/test/diff_scope_test.exs:27` runs 100 property runs, each
  planning every scoped step, and timed out after 60 s.
- `packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_hold_test.exs:77`
  asks an over-bound request to be refused within 1 s; the oracle is
  that it is not held for the 3 s hold.
- `ops/test/gates/read_only_beside_test.exs:52` waits 5 s for each held
  read-only step to start; the bound only limits how long a real
  failure takes to report.
- `ops/test/prompt_names_step_test.exs:8` failed once under load; the
  log keeps no failure text and it passes in 1 s locally.

Operator (2026-11-26): "Apply everything and start the implementation
at once", answering whether to rework the fragile tests.

## What Changes

- The budget test asserts the step is reported over its budget, with
  any measured duration.
- Preflight names its extract directory by the OS pid and a hash of
  the repository root, and the test globs its own root's directories
  only.
- The Markdown-only diff property runs 25 cases.
- The bounded hold asserts the over-bound request returns before the
  hold would have ended (under 3 s).
- The read-only overlap test waits up to 30 s for each start, the same
  bound as its `Task.await`.
- `prompt_names_step_test.exs` is left as it is until a failure with
  text is seen.

No behavior a gate grades changes; preflight's extract directory keeps
its prefix and is still removed after the check.

## Impact

The six test files above and `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`.
