## 1. Tables out of git

- [x] 1.1 Write `packages/gatehouse/test/gatehouse/doc_rules/generated_marker_test.exs` for `testing/FR-1039/S2` and `test/gatehouse/brief_tables_test.exs` for `S1` first. Verify red.
  {no-behavior: tests written red first; their faults are under 1.2}
- [x] 1.2 Move the gate and codemap tables to `_build/docs/` by D3, add `--gates` and `--codemap` to the brief, remove the tables from `docs/agents/`, remove the codemap row that `make-the-gates-agree` task 2.3 put in `generated:`, and drop the committed table comparison from `mix gates.check --write`. Move the `testing/FR-301` tests to the brief. Verify 1.1, `testing/FR-301/S1` and `S2`, and `mix precommit`.
  Fault-injection: packages/gatehouse/lib/gatehouse/brief.ex -- the gate table reads `Config.read()` from the working directory, not the given root
  Caught-by: packages/gatehouse/test/gatehouse/brief_tables_test.exs:29 -- "two lanes that each add a step merge with no conflict in docs, and the brief prints both"
  Fault-injection: packages/gatehouse/lib/gatehouse/doc_rules.ex -- `++ markers(docs)` removed, so a staged table marker is not refused
  Caught-by: packages/gatehouse/test/gatehouse/doc_rules/generated_marker_test.exs:12 -- "a staged gate table marker fails, naming the file and the marker"
  Fault-injection: packages/gatehouse/lib/gatehouse/table.ex -- `blank_fix?/1` answers false for a blank fix text
  Caught-by: packages/gatehouse/test/gatehouse/gates_test.exs:254 -- "verification/FR-046/S1 an added step without a table row fails"

## 2. Writers at commit

- [ ] 2.1 Write `packages/gatehouse_openspec/test/claude_plugin/commit_writers_test.exs` first for `testing/FR-1037/S1` to `S3`. Verify red: S1's background verdict fails `package_surface`. {tier: standard}
  Blocked: the hook and background-run wiring land in `hand-back-a-lane-after-a-trial-merge`, which is not done on `main` (checked 2026-11-06); writing S1 to S3 against it now would pin a hook it replaces.
- [ ] 2.2 Add `--staged` and `--cap` to `mix gatehouse.fix`, call it from the commit hook, and run the compile-needing writers first in the background gate run, by D1. Record the cap and a typical staged `format` run's time as `MEASURED`. Verify 2.1. Oracle: running every writer regardless of the diff passes S1 and S2, so S1 also asserts no other package's snapshot changed; running the snapshot writer in the hook passes S1 and fails S3's time bound.
  Blocked: depends on 2.1 and on `hand-back-a-lane-after-a-trial-merge`.

## 3. Lower on green

- [x] 3.1 Write `packages/gatehouse/test/gatehouse/bookkeeping/lower_on_green_test.exs` for `testing/FR-1038/S1` to `S4` first. Verify red.
  {no-behavior: tests written red first; their faults are under 3.2}
- [ ] 3.2 Add `lower_all/1` and `mix gatehouse.lower --commit`, and call it after a green background run by D2, committing the rows alone and skipping a dirty tree or a loop session. Verify 3.1, and count hand edits to ratchet files in the next wave's transcripts as `MEASURED`.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.lower.ex -- the verdict is ignored, so a red run lowers rows
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping/lower_on_green_test.exs:79 -- "a red run changes no ratchet file"
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.lower.ex -- stages with `git add -A` and restores nothing a writer touched
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping/lower_on_green_test.exs:113 -- "a writer that raises a row or touches another file has that change undone"
  Blocked: `lower_all/1` and `mix gatehouse.lower --commit` are done; calling them after a green background run waits on `hand-back-a-lane-after-a-trial-merge`, which owns that run. The `MEASURED` hand-edit count follows the wiring.
- [x] 3.3 Run `mix precommit`, `mix openspec.check` and `openspec validate tighten-ratchets-and-produce-derived-files --strict`.
  {no-behavior: gate runs; no logic}
