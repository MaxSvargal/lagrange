## Why

`Gatehouse.OpenSpec.Tasks` is the public reader of a `tasks.md` line
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex:10`), and
`status.ex`, `roadmap.ex`, `ready.ex`, `pending_graders.ex`,
`mutation_recorder.ex` and `metrics/history.ex` use it. Four other modules
of the same package parse the same line with a regex of their own
(MEASURED 2026-11-24 on `526adf831`), and they disagree on what a task is:

| Module | Regex | `- [~]` | indented |
|---|---|---|---|
| `packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex:10` | `^\s*- \[([ xX~])\]` | in progress | yes |
| `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:17` | `^\s*- \[([ xX])\]` | not a task | yes |
| `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:23` | `^\s*- \[([ xX])\]` | not a task | yes |
| `packages/gatehouse_openspec/lib/gatehouse/open_spec/person_files.ex:17` | `^- \[([ xX~])\]\s+N` | in progress | no |
| `packages/gatehouse_openspec/lib/gatehouse/open_spec/person_migration/tasks.ex:36` | `^(- \[([ xX~])\]\s+N\.?\s+)` | in progress | no |

The difference is not cosmetic. `ArchiveReady.tasks/2`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:79`)
counts as open only the boxes its regex matched and found blank, so a
change whose remaining tasks are `- [~]` reads as fully ticked to the
archive check, while `Status` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex:332`)
reads the same lines as in progress. `TaskLedger` treats a task an agent
turns from `- [ ]` to `- [~]` as a line that is no longer a task. A reader
of either module cannot see that choice; it sits in one character of a
regex.

No open change owns the reader. `hold-a-change-from-its-spec-file`
(approved) adds markers to `Gatehouse.OpenSpec.Tasks`, and
`read-a-products-openspec-dialect` (in progress) reads other ids and
metadata keys; neither moves these four parsers.

## What Changes

- **`Gatehouse.OpenSpec.Tasks.line/1` returns the indent and the lead**
  (`gates/FR-079`): the number of leading spaces and the text before the
  task text, so a caller that rewrites a line or reads only top-level
  tasks needs no regex of its own.
- **The four modules read lines through it.** Each keeps its result:
  `ArchiveReady` and `TaskLedger` drop `:in_progress` lines in a named
  step, `PersonFiles` and `PersonMigration.Tasks` keep only numbered lines
  at indent 0. The `[~]` behaviour of `ArchiveReady` is unchanged and
  becomes one visible line; whether it is right is a question for the
  person (design.md, Open question).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: the shape of `Gatehouse.OpenSpec.Tasks.line/1` (`gates/FR-079`).

## Impact

- `gatehouse_openspec`: `tasks.ex` (two more keys), `archive_ready.ex`,
  `task_ledger.ex`, `person_files.ex`, `person_migration/tasks.ex`; a new
  `tasks_line_test.exs`; `api.snapshot` if the type changes it.
- No output of `mix gatehouse.openspec.archive_ready`, `task_ledger`,
  the person-file checks or the migration changes.

## Non-Goals

- Counting `- [~]` as open in `ArchiveReady` or as a task in `TaskLedger`.
  Both are behaviour changes; design.md names the question.
- `packages/gatehouse/lib/gatehouse/merge_drivers.ex:21`: `gatehouse` does
  not depend on `gatehouse_openspec`, so the merge driver keeps its regex.
- `lagrange_loop`'s task matchers (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3520`,
  `packages/lagrange_loop/lib/lagrange/loop/tasks.ex:74`), which
  `split-the-runner-by-responsibility` is moving.

## Consumers

- `gatehouse_openspec`'s own checks and every product that runs
  `mix gatehouse.openspec.check` read the same results.
  Cost: two keys on one function and four call sites.
  Escape hatch: none needed; no setting changes.
