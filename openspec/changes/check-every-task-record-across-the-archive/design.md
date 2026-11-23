## Context

`TaskLedger` validates a note at tick time, on the diff's `tasks.md` files
only (`task_ledger.ex:1-16`). A test the record names can be renamed or
deleted by any later change. RESHER found this worth a weekly sweep; the
approved mutation change removes RESHER's sweep.

## Decisions

### D1. A task, not a gate step

Every archived `tasks.md` is read, so the run grows with the archive; a
commit gate would pay that on every commit for a fault no diff introduces.
`mix gatehouse.openspec.records` is run on demand or weekly.

### D2. Reuse the ledger's parse

Tasks and notes come from `TaskLedger.parse/1`; a note is a record when it
starts with a line of `tick_requires:`. The path is the note pattern's
`path` capture, as `shaped?/2` takes it (`task_ledger.ex:167-172`).

### D3. Archive and removed files

A path `openspec/changes/<id>/...` that is missing is looked up in
`openspec/changes/archive/*-<id>/...` (the ledger already maps renamed
changes this way at `task_ledger.ex:175`). A path listed in the
`removed_files:` file is a deliberate deletion (RESHER keeps such a list,
`test/platform_coverage.tsv`) and passes.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:1-16`,
  `:127`, `:167-172`: tick-time check of diff-touched files only.
- `ls packages/gatehouse_openspec/lib/mix/tasks` (origin/main `c75688f9c`):
  no records task.
- `openspec/changes/run-mutation-testing-on-demand-and-weekly/proposal.md:65`:
  RESHER deletes `mutants.records` and keeps `tick_requires:` "for the
  records check".
- RESHER `resher@3affbe59:tools/gates/mutants.ex:14-17` (`@record_line`) and `:33-36`
  (`records/4` with archive dirs and removed files), RESHER origin/main
  `3affbe59`; RESHER archived change 192, design.md D6 item 6, inventory row
  `test/gates/mutants_records_test.exs ... MOVE 202:2.1`.
