## 1. Subject fold

- [x] 1.1 Write `verification/FR-1208/S1` to `S3` first in `packages/gatehouse/test/gatehouse/commit_msg_subject_fold_test.exs`, running the hook script on message files; S1 is red on the base, where the subject is left and the check refuses. Then add the fold of design D1 to `commit-msg-repair`. Verify S1 to S3 and `commit_msg_repair_test.exs`. Oracle: cutting at column 72 without room for " ..." leaves a 76-character subject in S1; folding a merge subject fails S3.
  - Fault-injection: moved the cut search start from column 68 to 72 in `commit-msg-repair`, so a folded subject kept 76 characters.
  - Caught-by: `commit_msg_subject_fold_test.exs` S1 (both tests) and `commit_msg_repair_test.exs` FR-1208/S1.

## 2. The guard

- [x] 2.1 Write `verification/FR-1209/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/protected_paths_hook_test.exs`, feeding hook JSON to the guard with a fixture `.gatehouse.exs`, plus each of the 78 denials of the 2026-11-13 catalog that names a non-read-only target as an allowed case; S1 is red on the base, where no plugin guard exists. Then add the guard of design D2 to D4 and its `hooks.json` entry. Verify S1 to S4. Oracle: building a regex from the target text crashes S1; resolving `$S` as empty denies S2.
  - Fault-injection: made a target holding a variable or substitution always allowed, then made `sed -i` not a writer, in `protected_paths.ex`.
  - Caught-by: `protected_paths_hook_test.exs`: the spellings and write-command cases (red on both), S3 (red on the second).
- [ ] 2.2 After 2.1, add two lines to the `lagrange-lane-protocol` skill: a subagent waits with Monitor and calls no session tools; a pattern with `*`, `=` or `[` is quoted. Verify `mix openspec.check` passes its prompt-names check. {no-behavior: text only}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stop-the-guard-and-commit-hook-false-refusals --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
