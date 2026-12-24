## 1. The generators (`verification/FR-9102` to `verification/FR-9105`)

- [x] 1.1 Write `verification/FR-9102/S1` to `verification/FR-9105/S2` first in `ops/test/gen_test.exs`, red on the base where `Ops.Gen` does not exist. Then add `ops/lib/gen.ex`, the five shapes under `ops/lib/gen/` and the five `lagrange.gen.*` tasks. Fault-injection plan: write over an existing file (caught by `verification/FR-9103/S1`); write the test file before the no-clobber check (caught by `verification/FR-9103/S1`, whose test file must be absent); append a second `## ADDED Requirements` heading (caught by `verification/FR-9104/S1`); take ids by hand from the map when no override is given (caught by `verification/FR-9105/S1`). {tokens: 60000}
  Verify: `cd ops && mix test test/gen_test.exs` green (run on 178).
  Already on the base: `ops/lib/gen.ex`, `ops/lib/gen/*.ex`, the five `ops/lib/mix/tasks/lagrange.gen.*.ex` and `ops/test/gen_test.exs` tagging all seven scenarios (5ca82f3251); the suite is run by the orchestrator's end-of-batch check.
  Fault-injection: the four plans above. Caught-by: `ops/test/gen_test.exs`.

## 2. The skill

- [x] 2.1 {no-behavior: documentation line} Name the five commands, one line each, in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, keeping it under 200 lines. Verify `wc -l` prints under 200. {tokens: 5000}
  Verify line: lines 146 to 150 of the skill name the five commands; `wc -l` prints 198.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate generate-the-shapes-agents-repeat --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
