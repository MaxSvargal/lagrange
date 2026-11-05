## 1. Tables out of git

- [ ] 1.1 Write `packages/gatehouse/test/gatehouse/doc_rules/generated_marker_test.exs` for `testing/FR-1039/S2` and `test/gatehouse/brief_tables_test.exs` for `S1` first. Verify red.
- [ ] 1.2 Move the gate and codemap tables to `_build/docs/` by D3, add `--gates` and `--codemap` to the brief, remove the tables from `docs/agents/`, remove the codemap row that `make-the-gates-agree` task 2.3 put in `generated:`, and drop the committed table comparison from `mix gates.check --write`. Move the `testing/FR-301` tests to the brief. Verify 1.1, `testing/FR-301/S1` and `S2`, and `mix precommit`.

## 2. Writers at commit

- [ ] 2.1 Write `packages/gatehouse_openspec/test/claude_plugin/commit_writers_test.exs` first for `testing/FR-1037/S1` to `S3`. Verify red: S1's background verdict fails `package_surface`.
- [ ] 2.2 Add `--staged` and `--cap` to `mix gatehouse.fix`, call it from the commit hook, and run the compile-needing writers first in the background gate run, by D1. Record the cap and a typical staged `format` run's time as `MEASURED`. Verify 2.1. Oracle: running every writer regardless of the diff passes S1 and S2, so S1 also asserts no other package's snapshot changed; running the snapshot writer in the hook passes S1 and fails S3's time bound.

## 3. Lower on green

- [ ] 3.1 Write `packages/gatehouse/test/gatehouse/bookkeeping/lower_on_green_test.exs` for `testing/FR-1038/S1` to `S4` first. Verify red.
- [ ] 3.2 Add `lower_all/1` and `mix gatehouse.lower --commit`, and call it after a green background run by D2, committing the rows alone and skipping a dirty tree or a loop session. Verify 3.1, and count hand edits to ratchet files in the next wave's transcripts as `MEASURED`.
- [ ] 3.3 Run `mix precommit`, `mix openspec.check` and `openspec validate tighten-ratchets-and-produce-derived-files --strict`.
