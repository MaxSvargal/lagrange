## Why

A task's `Fault-injection:` and `Caught-by:` notes point at test files. The
platform checks a note's path once, when the diff ticks the task; a file
renamed or deleted later leaves a dead record that nothing reports:

- `Gatehouse.OpenSpec.TaskLedger.unnoted/3` checks the notes of ticked tasks
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:127`),
  and `shaped?/2` tests that the path exists (`task_ledger.ex:167-172`), but
  the ledger reads only the `tasks.md` files the diff touches
  (`task_ledger.ex:1-16`).
- `packages/gatehouse_openspec/lib/mix/tasks/` holds no task that reads every
  record.

RESHER change `202-finish-retiring-gate-tests`, task 2.1, asks for Lagrange
drafts for the items of D6 of its archived change 192
(`192-retire-own-gate-tooling-tests`, design.md D6, item 6: the weekly check
of the `Fault-injection:` and `Caught-by:` records of the archive). RESHER
runs `mix mutants.records` (`resher@3affbe59:tools/gates/mutants.ex:14-17`, `:33-36`), and the
approved `run-mutation-testing-on-demand-and-weekly` deletes that task from
RESHER (`openspec/changes/run-mutation-testing-on-demand-and-weekly/proposal.md:65`)
with no platform replacement for the archive-wide check.

## What Changes

- `mix gatehouse.openspec.records` (`verification/FR-1398`) reads every
  `tasks.md` under `openspec/changes/`, archive included, and for each
  ticked task's note that starts with a line of `openspec: [tick_requires:]`
  checks that its path exists. A path into `openspec/changes/<id>/` also
  resolves to `archive/*-<id>/`. A path listed in the file
  `openspec: [removed_files:]` names (one path per line) is accepted. Each
  dead record prints as `<tasks.md>:<line>: <label> names <path>, which does
  not exist`; any dead record exits 1.
- It runs in no commit gate. A host's weekly unit can call it.

## Non-Goals

- Changing what a note must hold at tick time (`verification/FR-1074`).
- Scheduling: the weekly timer of `run-mutation-testing-on-demand-and-weekly`
  (approved, design D9) is a natural caller; wiring it is that change's or a
  later one's work.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: adds `verification/FR-1398`, the archive-wide record check.

## Impact

- New `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.records.ex`,
  reusing `TaskLedger.parse/1` and its note pattern; the `removed_files:`
  default `nil` in `open_spec.ex`.
