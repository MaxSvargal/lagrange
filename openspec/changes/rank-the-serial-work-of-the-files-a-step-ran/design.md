## Context

`Gatehouse.Tests.SerialReport.print_step/5` ranks the rows for the `files` it is given and its doc says they are the files the step ran. Its one caller, `Gatehouse.Tests.Lanes.run/3` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:875`), passes `selection.tests`. Since `spend-the-prepush-on-what-changed`, a file that passed on its inputs is selected and then skipped, so the selection is larger than the run.

## Evidence

From the `dedupe-1204` prepush log of 2026-12-04: `[affected] 132 of 2608 test files selected`, two items run (`lagrange_hosting` and `lagrange_observability`, one `domain_test.exs` each, 0 tests) and one contract item (25 tests). The report's ten rows: eight `packages/lagrange_host/test` modules (92, 80, 20, 16, 10, 7, 6, 6 s), `pooler_lookup_role_test.exs` (5 s) and `old_names_test.exs` (5 s). None of the ten appears in a `mix test` line of that step.

## Goals / Non-Goals

Goal: the step's rows come from the files it ran. Non-goal: a new ranking, or a change to `mix gatehouse.durations --serial`.

## Decisions

**D1. The caller passes the started lanes' files.** At the call, `lanes` holds each started lane's `mix test` arguments; the test files among them, relative to the root, are the files the step ran. Passing those keeps `print_step/5` as it is. Rejected: filtering inside `print_step/5` by the pass records, which would read the pass store a second time and duplicate the selection's own skip.

**D2. No files, no report.** `print_step/5` already prints nothing for no rows; an empty file list gives no rows. The scenario S2 holds this so a later caller does not fall back to the selection.

## Risks / Trade-offs

- [Contract lanes run files outside the package tree] → their files are relative to the root like the others; a file with no recorded time is no row, as today.
