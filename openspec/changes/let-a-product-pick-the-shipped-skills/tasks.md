## 1. The product's declaration

- [ ] 1.1 Write `coding-loop/FR-380/S1` to `S4` first in `packages/gatehouse_openspec/test/skills_install_test.exs`; S1 and S2 are red while the install copies every shipped skill. Then add `:skills` to `Gatehouse.Config`'s known keys, `SkillsInstall.declared/1` by design D1, the `:declared` option of `SkillsInstall.run/2`, and stale rows by design D3; the mix task passes `declared/1` of the working directory. Verify S1 to S4 and `coding-loop/FR-128` to `FR-130`. Fault-injection plan: drop the stale pass from install; S2 finds the reviewer's files and the orchestrator's rows and fails. Oracle: S3's hand-added row is the one RESHER's person commit added, and a check that reports every undeclared shipped file as missing names the reviewer's files, which S3 forbids. {tokens: 60000}

## 2. Harnesses and the MCP entry

- [ ] 2.1 Write `coding-loop/FR-128/S4`, `coding-loop/FR-131/S4` and `S5` first in the same file, and move `coding-loop/FR-131/S1` to `S3` to `role: :operator`; S4 of FR-128 is red while `codex` is an unknown agent. Then add `codex` and `agents` by the design's harness table and D7, the loop-role rule of FR-131, the empty-file removal of D3 and the whole-file Codex entry of D6. Verify the FR-128 and FR-131 scenarios. Fault-injection plan: keep `cursor`'s own copy when `codex` writes `.agents/skills/`; FR-128/S4 finds `.cursor/skills/` and fails. Oracle: the harness paths come from the docs cited in the design, not from the code under test. {tokens: 50000}

## 3. The operator role

- [ ] 3.1 Write `coding-loop/FR-383/S1` to `S4` first in the same file over a `git init` fixture; S1 is red while `--role` is unknown. Then add the operator role by design D2, D4 and D5: its skill set, `.gatehouse/skills.local.json`, the exclude block, the `tracked` and `unexcluded` reports, the adoption and keep-on-remove of D4, and `--role` in the mix task. Verify S1 to S4 and every earlier scenario of the file. Fault-injection plan: write the exclude block without the local record's line; S1's `git status --porcelain` prints `.gatehouse/skills.local.json` and fails. Oracle: S1 asserts with git itself, not with the block's text. {tokens: 80000}
- [ ] 3.2 Update `packages/gatehouse_openspec/README.md`, `CHANGELOG.md`, the `mix gatehouse.openspec.skills` moduledoc and the install line of the `lagrange-orchestrator` skill to the roles, the declaration and the four agents. Verify `mix test test/claude_plugin_test.exs` and `ops/test/skill_names_test.exs` pass. {no-behavior: documentation; the behaviour is graded by 1.1 to 3.1} {tokens: 15000}

## 4. Gates

- [ ] 4.1 Run the package's suite, `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate let-a-product-pick-the-shipped-skills --strict`. Verify each exits 0 or reports only findings that fail on the base alone. {no-behavior: gate runs; no logic} {tokens: 20000}
