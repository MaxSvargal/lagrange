## 1. The reader

- [x] 1.1 Create `packages/gatehouse_openspec/test/gatehouse/open_spec/tasks_line_test.exs` with a `# protects:` header for `gates/FR-079`, and write `S1` and `S2` first, red while `line/1` returns no `indent` or `lead`. Then add the two keys to `Tasks.line/1` and `Tasks.parse/1` as design D1 states. Verify `S1`, `S2`, `ready_test.exs`, `status*_test.exs` and `roadmap*_test.exs` green, and `mix gatehouse.api` (rewrite `gatehouse_openspec/api.snapshot` with `--write gatehouse_openspec` if the type is recorded). Oracle: a lead computed from the trimmed line loses the indent, so `lead <> text` differs from `S2`'s line. {tokens: 20000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex -- `indent` counted after the `- `.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/tasks_line_test.exs -- `gates/FR-079/S2`.

## 2. Characterization first

- [x] 2.1 Write characterization tests, green on the base, for the cases design.md Evidence names as untested: in `archive_ready_test.exs` a change whose last task is `- [~]` (today: no "not ticked" reason) and one with an indented `- [ ]` sub-task; in `task_ledger_test.exs` a task turned from `- [ ]` to `- [~]` and an indented note under a `- [~]` line; in `person_files_test.exs` an indented numbered task (today: not a task) and a `- [x] 1.2` line with no text; in `needs_person_migrate_test.exs` a task numbered `1.2.` with a dot, rewritten as the base rewrites it. Verify each new case green on the base and its expected value copied from the base's output. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex -- `ArchiveReady` counting `[~]` as open.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_ready_test.exs -- the `- [~]` case of `archive_ready_test.exs`.

## 3. The callers

- [x] 3.1 After 1.1 and 2.1, move `ArchiveReady.tasks/2` and `TaskLedger.parse/1` onto `Tasks.line/1`/`parse/1` with the explicit `:in_progress` step of design D2, and delete `@task_line` and `@task`. Verify `archive_ready_test.exs` and `task_ledger_test.exs` (with 2.1's cases) green. Oracle: dropping the `:in_progress` step makes the `[~]` case of `archive_ready_test.exs` report "1 of 2 tasks ... are not ticked" and fail. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- `TaskLedger` reading `:in_progress` as ticked.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs -- the `- [ ]` to `- [~]` case of `task_ledger_test.exs`.
- [x] 3.2 After 3.1, move `PersonFiles.tasks/1` and `PersonMigration.Tasks.rewrite/4` onto `Tasks.line/1` with the `indent == 0` and numbered filter of design D2, `PersonMigration` writing `lead <> text`, and delete both regexes. Verify `person_files_test.exs` (with 2.1's cases) and `needs_person_migrate_test.exs` green. Oracle: a filter without `indent == 0` makes 2.1's indented numbered task a person task and fails it. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_migration/tasks.ex -- `PersonMigration` rebuilding the line as `"- [#{box}] #{id} " <> text`, which drops a `1.2.` dot.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/needs_person_migrate_test.exs -- the dotted-number case 2.1 adds to `needs_person_migrate_test.exs`.

## 4. Gates

- [x] 4.1 Verify `git grep -n '~r.*- \\\[' -- packages/gatehouse_openspec/lib` lists only `tasks.ex`, then run `mix precommit`, the `gatehouse_openspec` suite, `mix gatehouse.openspec.check` and `openspec validate read-every-task-line-through-one-parser --strict`; each exits 0. {no-behavior: gate runs} {tokens: 8000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
