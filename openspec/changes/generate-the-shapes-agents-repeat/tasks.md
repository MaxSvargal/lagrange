## 1. The generators (`verification/FR-9102` to `verification/FR-9105`)

- [ ] 1.1 Write `verification/FR-9102/S1` to `verification/FR-9105/S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/gen_test.exs`, red on the base where `Gatehouse.OpenSpec.Gen` does not exist. Then add `packages/gatehouse_openspec/lib/gatehouse/open_spec/gen.ex`, the five shapes under `gen/` and the five `lagrange.gen.*` tasks. Fault-injection plan: write over an existing file (caught by `verification/FR-9103/S1`); write the test file before the no-clobber check (caught by `verification/FR-9103/S1`, whose test file must be absent); append a second `## ADDED Requirements` heading (caught by `verification/FR-9104/S1`); take ids by hand from the map when no override is given (caught by `verification/FR-9105/S1`). {tokens: 60000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/gen_test.exs` green (run on 178).

## 2. The skill

- [ ] 2.1 {no-behavior: documentation line} Name the five commands, one line each, in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, keeping it under 200 lines. Verify `wc -l` prints under 200. {tokens: 5000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate generate-the-shapes-agents-repeat --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
