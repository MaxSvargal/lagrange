## 1. Tables out of git

- [ ] 1.1 Write `packages/gatehouse/test/gatehouse/doc_rules/generated_marker_test.exs` for `testing/FR-1039/S2` and `test/gatehouse/brief_tables_test.exs` for `S1` first. Verify red.
- [ ] 1.2 Move the gate and codemap tables to `_build/docs/` by D3, add `--gates` and `--codemap` to the brief, and remove the tables from `docs/agents/`. Verify 1.1 and `mix precommit`.

## 2. Writers at commit

- [ ] 2.1 Write `packages/gatehouse_openspec/test/claude_plugin/commit_writers_test.exs` first for `testing/FR-1037/S1` and `S2`. Verify red: S1's commit lacks the snapshot row.
- [ ] 2.2 Add `--staged` to `mix gatehouse.fix` and call it from the commit hook by D1. Verify 2.1. Oracle: running every writer regardless of the diff passes both scenarios, so S1 also asserts no other package's snapshot changed.

## 3. Lower on green

- [ ] 3.1 Write `packages/gatehouse/test/gatehouse/bookkeeping/lower_on_green_test.exs` for `testing/FR-1038/S1` to `S3` first. Verify red.
- [ ] 3.2 Add `lower_all/1` and call it after a green background run by D2. Verify 3.1, and count hand edits to ratchet files in the next wave's transcripts as `MEASURED`.
- [ ] 3.3 Run `mix precommit`, `mix openspec.check` and `openspec validate tighten-ratchets-and-produce-derived-files --strict`.
