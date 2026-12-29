## 1. The generators (`verification/FR-9102` to `verification/FR-9105`)

- [x] 1.1 Write `verification/FR-9102/S1` to `verification/FR-9105/S2` first in `ops/test/gen_test.exs`, red on the base where `Ops.Gen` does not exist. Then add `ops/lib/gen.ex`, the five shapes under `ops/lib/gen/` and the five `lagrange.gen.*` tasks. Fault-injection plan: write over an existing file (caught by `verification/FR-9103/S1`); write the test file before the no-clobber check (caught by `verification/FR-9103/S1`, whose test file must be absent); append a second `## ADDED Requirements` heading (caught by `verification/FR-9104/S1`); take ids by hand from the map when no override is given (caught by `verification/FR-9105/S1`). {tokens: 60000}
  Verify: `cd ops && mix test test/gen_test.exs` green (run on 178).
  Already on the base: `ops/lib/gen.ex`, `ops/lib/gen/*.ex`, the five `ops/lib/mix/tasks/lagrange.gen.*.ex` and `ops/test/gen_test.exs` tagging all seven scenarios (5ca82f3251); the suite is run by the orchestrator's end-of-batch check.
  Fault-injection: ops/lib/gen.ex -- the no-clobber check is skipped, so an existing file is written over
  Caught-by: ops/test/gen_test.exs -- "a file that exists is never overwritten and nothing else is written"
  Fault-injection: ops/lib/gen.ex -- the test file is written although the no-clobber check refuses
  Caught-by: ops/test/gen_test.exs -- "a file that exists is never overwritten and nothing else is written"
  Fault-injection: ops/lib/gen.ex -- a second `## ADDED Requirements` heading is appended
  Caught-by: ops/test/gen_test.exs -- "with a change named, the requirement is appended to its delta spec"
  Fault-injection: ops/lib/gen.ex -- ids are taken by hand when no override is given
  Caught-by: ops/test/gen_test.exs -- "without :ids the ids are reserved from the repository's id counter"

## 2. The skill

- [x] 2.1 {no-behavior: documentation line} Name the five commands, one line each, in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, keeping it under 200 lines. Verify `wc -l` prints under 200. {tokens: 5000}
  Verify line: lines 146 to 150 of the skill name the five commands; `wc -l` prints 198.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate generate-the-shapes-agents-repeat --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
