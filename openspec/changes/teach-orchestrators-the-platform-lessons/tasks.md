## 1. The references

- [ ] 1.1 Write `coding-loop/FR-1900/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs`, beside the `coding-loop/FR-435` case, with a lesson shape check over a copy in a temporary directory; S1 is red on a tree without the three files. The three references and the SKILL.md links are on the branch already. Verify the file passes, and `ops/test/skill_names_test.exs` and `packages/gatehouse_openspec/test/claude_plugin_test.exs` stay green (every mix task, loop tool and reference the new files name exists, SKILL.md under 300 lines). {tokens: 20000}
  Fault-injection plan: packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs -- the shape check reads only the first lesson: S2 with lesson 3 broken fails
  Oracle: a lessons file with every `Why:` line but no `How:` line passes a check that looks for `Why:` only; a second case drops one `How:`.

## 2. The cycle

- [ ] 2.1 Write `coding-loop/FR-1901/S1` first in the same test file. SKILL.md already holds the section on the branch. Verify the case passes and the `coding-loop/FR-435` case stays green. {tokens: 10000}
  Fault-injection plan: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- the landing step drops "delivery check": S1 fails

## 3. Gates

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate teach-orchestrators-the-platform-lessons --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 8000}
