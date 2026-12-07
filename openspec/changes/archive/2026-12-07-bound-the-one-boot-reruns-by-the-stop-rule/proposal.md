## Why

The lane building `rerun-failed-tests-in-one-boot` stopped before its
first task (`openspec/changes/rerun-failed-tests-in-one-boot/tasks.md`,
"Blocked, 2026-11-25"). Its parallel reruns (`testing/FR-1472`) contradict
the stop rule of `testing/FR-1302`, and `mix test --repeat-until-failure`
ends the whole boot at the first red round, so one boot cannot give each
test three runs and the flake verdict of `testing/FR-1473` together (see
`## Evidence` in `design.md`).

Approved by the operator on 2026-11-25 ("apply all the optimizations",
answering the tests-research-1126 findings; the lane's recommended
options).

## What Changes

- **A partition's reruns take at most three boots (`testing/FR-1471`).**
  The first boot runs every failed test of the partition with
  `--repeat-until-failure 2` (three runs). When a round fails, the next
  boot repeats the tests that have not failed yet for the rounds left. A
  module whose `setup_all` failed gets its own boot beside the located
  tests; a boot that ends naming no failed test falls back to one boot
  per test.
- **Reruns run in parallel only when every failure is rerun
  (`testing/FR-1472`).** With `GATEHOUSE_KEEP_GOING=1` the partitions
  rerun at the same time within the lane budget. Under the stop rule
  they rerun one after another in the order their lanes failed, as
  `testing/FR-1302` says.

## Non-Goals

- Which failures qualify for a rerun, or how a flake is recorded.
- The replay on the RESHER tree (task 2.2 of the base change), which
  needs the check host.

## Impact

`packages/gatehouse` (`Gatehouse.Tests.Lanes`, rerun phase).
