## Context

`ScenarioReport` is the kit's formatter for loop verdicts: one TSV row per
test, appended (`scenario_report.ex:1-34`). A product's coverage view needs
the opposite shape: one entry per scenario, surviving partial and parallel
runs.

## Decisions

### D1. Scenario ids from the named tags

`scenario/1` reads every tag in `tests: [scenario_tags:]` (default
`[:scenario]`, today's behaviour) and splits list values. The TSV row keeps
one cell; with several ids it joins them with `,` instead of `inspect`.

### D2. The merged file

At `suite_finished` the formatter, when `scenario_results:` is set, takes a
lock directory beside the file (`File.mkdir/1` until it succeeds, bounded by
the kit's wait factor), reads the JSON, merges, writes to a temp file and
renames it. The worst result orders `failed > invalid > skipped > passed`.
The lock and rename are the form RESHER tested
(`resher@3affbe59:tools/gates/criterion_formatter.ex:116-121`, two lanes test).

Rejected: one file per lane merged by a reader. Every reader would then
repeat the merge.

## Evidence

- `packages/lagrange_test_kit/lib/lagrange_test_kit/scenario_report.ex:24-34`:
  append to `LOOP_REPORT`, one run.
- `scenario_report.ex:95-98`: `tags[:scenario]` only; lists are inspected.
- `packages/gatehouse/lib/gatehouse/tests/settings.ex:64`: `key_tags:`
  exists for keying, not for the report.
- RESHER `resher@3affbe59:tools/gates/criterion_formatter.ex:61-67` (`events/1`) and
  `:116-121` (`update/3` under a lock), RESHER origin/main `3affbe59`; tests
  `criterion_formatter_test.exs` (9) and `criterion_formatter_lanes_test.exs`
  (2); RESHER archived change 192, design.md D6 item 5.
