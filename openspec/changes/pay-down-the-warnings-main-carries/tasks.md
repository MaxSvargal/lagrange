## 1. Complexity

- [ ] 1.1 Write a `complexity.ceiling` for `lagrange_billing`, `lagrange_hosting`, `lagrange_loop`, `lagrange_storage` and `live_optimistic` at today's measure by design D1, in one commit naming each. Verify `mix gatehouse.step complexity` reports none of the five as "no row". Oracle: a file with every row at 999 also clears "no row", so the commit's rows must equal the measures in the design's table. {no-behavior: row files; no logic}
- [ ] 1.2 Bring `gatehouse` under its rows by design D2, one module or function per commit, starting with `PackageSurface` (1,150 lines) and `Tests.Lanes.run/3` (120 lines). Verify after each commit that `packages/gatehouse` tests pass with no test file changed and that the count it targets fell; lower the row with `--write`. Fault-injection plan: one split that drops a delegate for a public function; `mix gatehouse.step package_surface` and the package's tests name it. Oracle: moving code into a new file under 400 lines while keeping a 1,150-line module passes the module count only if the old module shrank, so each commit message names the before and after line counts.
- [ ] 1.3 The other packages of the design's table: bring each count under its row by design D2, or, for a deliberate limit, ask a person for a decided raise by design D3 (attended). Verify `mix gatehouse.step complexity` prints `clean`. Oracle: a raise with no `# change:` line passes the count and fails `verification/FR-1093` once that lands, so each raised row carries it.

## 2. Rule tests

- [ ] 2.1 Triage each of the ten files in the design by design D4 and record the outcome per file in the design. Where the detector is wrong, write the test first in `packages/gatehouse/test/gatehouse/tests/rule_tests_test.exs` under `@tag subject: "testing/FR-085"`: a test file that parses fixtures it lists with `Path.wildcard/1` under its own `test/fixtures` directory is not counted, and one that wildcards `lib/` still is; red on `main`. Then narrow the detector. Verify `mix gatehouse.step rule_tests` prints no finding. Fault-injection plan: drop the `lib/` case from the narrowing; the second assertion fails. Oracle: adding all ten files to `ops/baselines/rule_tests.tsv` also silences the step, so the commit adds a row only for a file the design marks "recorded by a person".

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate pay-down-the-warnings-main-carries --strict`. Verify each exits 0 and that `precommit` prints no `complexity` or `rule_tests` warning. {no-behavior: gate runs; no logic}
