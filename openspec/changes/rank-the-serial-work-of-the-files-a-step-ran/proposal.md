## Why

The owner asked (translated) to analyze and improve the speed of the checks and tests. The first input of that work is the `affected` step's "serial work that bounded the step" report (`testing/FR-1245`), and it names modules the step never ran.

In the Lagrange prepush of the `dedupe-1204` lane on 2026-12-04 (`affected` failed at load 14.2 and reran), the step selected 132 of 2608 test files, skipped those that had passed on their inputs, and ran two items: `lagrange_hosting/test/lagrange/hosting/domain_test.exs` and `lagrange_observability/test/lagrange/observability/domain_test.exs`, plus a contract item, 25 tests in all. Its report then printed ten rows, eight from `packages/lagrange_host/test` (`loop_host_prepush_test.exs` 92 s, `loop_host_checkouts_test.exs` 80 s, `toolchain_backends_test.exs` 20 s, and so on), none of which ran. The cause: `Gatehouse.Tests.Lanes` passes `selection.tests`, the whole selection, to `Gatehouse.Tests.SerialReport.print_step/5` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:875`), while the function's doc and `testing/FR-1245/S2` say "the files it ran".

A report that names the wrong modules sends the next speed-up to tests that did not cost the step anything.

## What Changes

- **The step ranks what it ran (`testing/FR-1752`).** The serial report at the end of a test step reads the files of the lanes the step started, not the files it selected. A file skipped because it passed on its inputs is not a row.
- A step that ran no test file prints no serial report.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1752` (added). It narrows the step half of `testing/FR-1245`, which `spend-a-gates-wall-time-on-its-idle-cores` adds and has not archived.

## Non-Goals

- Changing `mix gatehouse.durations --serial`, which ranks the whole store on purpose.
- Changing how the rows are ranked or how many are printed (`testing/FR-1291`).
- Speeding up any test named in the wrong rows.

## Impact

- gatehouse: `Gatehouse.Tests.Lanes` (the call at `lib/gatehouse/tests/lanes.ex:875`) and `Gatehouse.Tests.SerialReport.print_step/5`.

## Metric

MEASURED 2026-12-04 in the dedupe-1204 prepush log: 8 of 10 serial report rows name files the step never ran (`serial_report_rows_not_run` 8). Target 0. No time saved by itself. Falsified if, after the change, a prepush log's serial report names a file that appears in no `mix test` line of the same step.
