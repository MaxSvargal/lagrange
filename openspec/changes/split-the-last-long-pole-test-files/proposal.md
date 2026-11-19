## Why

The `affected` step of Lagrange's prepush ends when its slowest item ends,
and an item is one test file. Once `run-the-sync-test-modules-async-and-split-the-long-poles`
splits `test_kit_build_test` and `lanes_one_compile_test`, and
`spend-the-prepush-on-what-changed` (task 5.1) splits `loop_host_prepush_test`
and `loop_host_checkouts_test`, the next long poles are four files that
each run all their tests in one BEAM:

| file | tests | async | Mac store median (M, load-inflated) |
|---|---|---|---|
| `packages/gatehouse/test/gatehouse/githooks_commit_gate_test.exs` | 6 | true | 514 s |
| `packages/lagrange_host/test/host_probe_loop_test.exs` | 16 in 12 describes | false (cwd) | 137 s |
| `packages/lagrange_host/test/loop_host_unit_restart_test.exs` | 6 in 4 describes | true | 115 s |
| `packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs` | 15 | false | 120 s on dev1 (M, `7ae68a9f`), 119 s (`939c62e1`) |

(MEASURED 2026-11-18, design.md, Evidence.)
Each boots git repositories or a mix project in a temporary directory per
test, so the time is in the tests, not in a shared setup, and splits well.

## What Changes

- **Split each of the four files into parts (`testing/FR-1365`)**, each its
  own test file and module in the same directory, with a shared helper
  module under the package's `test/support` where the parts need one. The
  parts together hold every test of the original, under the same names,
  and keep the original's async flag and its sync reason.
- `gatehouse_install_test.exs` is split only after
  `run-the-sync-test-modules-async-and-split-the-long-poles` is on main,
  which edits that file.

## Non-Goals

- Making the sync files async: `run-the-sync-test-modules-async-and-split-the-long-poles` owns that.
- The two loop host files of `spend-the-prepush-on-what-changed` task 5.1.
- The order in which items start (`start-the-long-poles-first`).
- Making each test faster (`make-tests-fast-by-construction`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1365` (added).

## Impact

- gatehouse: tests only (`githooks_commit_gate_test.exs`,
  `gatehouse_install_test.exs`, a support module if needed).
- lagrange_host: tests only (`host_probe_loop_test.exs`,
  `loop_host_unit_restart_test.exs`, `test/support`).
- No library code.

## Metric

ESTIMATED: on dev1 the longest of these four after the splits is about
half of today's (the install file 120 s -> about 60 s), so about 60 s off
a run in which they bound the step's tail; on the Mac about 340 s (514 s
-> about 170 s for the commit gate file). The saving counts only when the
other poles above are split first. Falsified if, after the change, the
slowest part of each file on dev1 records more than 60% of its original
file's median (task 1.1 baseline).
