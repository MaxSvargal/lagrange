## Context

`record_passes/2` records a pass for a file with `passed > 0` and a skip
for one with `skipped > 0`; a file that ran with zero tests has neither.
`Prediction.fill/4` gives a file with no duration row its static test
count times the directory median. `note/4` adds "global" to `parts` when
the run tagged machine-global tests, even when they were only excluded.

## Decisions

- D1. A file whose modules all ran and defined no test is recorded with
  `record_skip/2`; a file that gains a test changes its key.
- D2. `fill/4` takes the sum of the file's own `:tests` rows when it has
  any, else the static count times the median.
- D3. The tier read for an item follows the item's kind
  (`:machine_global` for a machine-global item, with or without a serial
  lane); the tier recorded follows `passed_parts`.

## Evidence

tests-research-1126, lagrange report, findings 11 to 13 (dev1,
2026-11-25): dwr-1125b:921-923 `Result: 0 tests` with 54 of its 63 lane
seconds; garage-1125b:1008-1009; Axonn pin-1124s:3043 `domain_test.exs`
62 s of boot; relay-1125:1252 `predicted 2.1 s, ran 119 s` for the
machine-global hosting item, the same in gates-1124w and 1124z; Axonn r0
Docker lanes predicted 0 to 250 s and run 1250 to 4500 s.
