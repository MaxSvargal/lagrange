## Context

`Gatehouse.Tests.Lanes` reruns each failed test in a separate `mix test` run, serially across partitions. The boot, not the test, is the cost.

## Decisions

- One boot per partition runs every failed test of that partition with `--repeat-until-failure 3` (ExUnit 1.17 or later) and reads a verdict per test.
- Partitions rerun in parallel up to the lane budget that `Gatehouse.Budget` already computes.
- A test is a flake only if it passes in all three repeats; a failure in any repeat keeps it red.

## Risks

A test that leaks state to a later test in the same boot could pass or fail differently than alone. The replay compares verdicts with the per-test reruns on 10 runs.
