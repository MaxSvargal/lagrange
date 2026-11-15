## 1. Scope from argv

- [x] 1.1 Write `coding-loop/FR-360/S1` and `S2` first in `ops/test/loop_rehearsal_scope_test.exs` with a fixture repository; S2 is red on the base, where `LAGRANGE_PREPUSH=1` switches the scope. Then make the step take `--scope` (design D3) and delete the environment branch. Verify S1, S2 and the existing `loop.rehearsal` tests. Oracle: keeping the environment fallback passes S1 and fails S2.
  - Verified: `mix test ops/test/loop_rehearsal_scope_test.exs` 6 passed (S1, S2 and the existing scope tests).
  - Fault-injection: `parse_scope/1` falls back to `LAGRANGE_PREPUSH` when no `--scope` is given.
  - Caught-by: `coding-loop/FR-360/S2` in `ops/test/loop_rehearsal_scope_test.exs` (5 of 6 passed; S1 stays green).

## 2. Mirror base and pass line

- [x] 2.1 Write `testing/FR-1234/S1` to `S3` first in `packages/gatehouse/test/gatehouse/base_mirror_test.exs` with a local bare remote and an injected fetch age; S1 is red on the base, where the stale `main` is used. Then add the fetch, the age and the refusal of design D1 and D2 for recorded gates. Verify S1 to S3, `base_ref_test.exs` and `base_source_test.exs`. Oracle: comparing with the local branch instead of the upstream ref passes S1; ignoring the age passes S3.
  - Verified: base_mirror_test, base_ref_test, base_source_test, gates_diff_base_test and pass_import_test, 36 passed (run with the support fixture loaded; the package suite needs the gate runner).
  - Fault-injection: the not-behind check skipped (local branch compared only); the fetch-age gate ignored (never fetches).
  - Caught-by: `testing/FR-1234/S1` and the fetch-again test (2 of 6 failed); `testing/FR-1234/S3` plus both (3 of 6 failed).
- [x] 2.2 After 1.1 and 2.1, write `testing/FR-1235/S1` and `S2` first in `packages/gatehouse/test/gatehouse/pass_line_test.exs`; S1 is red on the base. Then print the base, scope and count of design D4. Verify S1 and S2. Oracle: printing the count only when non-zero fails S2.
  - Verified: pass_line_test (4), base_mirror_test and base_source_test, 13 passed together; ops loop_rehearsal_scope_test 7 passed.
  - Fault-injection: the judged line printed only when the count is above 0.
  - Caught-by: `testing/FR-1235/S2` in `pass_line_test.exs` (3 of 4 passed).

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate judge-every-verdict-against-the-mirror --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
  - Verified: `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate judge-every-verdict-against-the-mirror --strict` each exited 0.
