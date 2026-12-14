## 1. Lessons

- [x] 1.1 Add lessons 24 to 27 and extend lessons 2, 12, 14, 21 and 22 of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lessons.md` as the proposal lists, each as a rule, a Why in general terms and a How, with no host, account, owner quote or date. Verify `mix test packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs` passes and `mix gatehouse.doc_rules` reports no new finding. {tokens: 20000}
  {no-behavior: text of a skill reference; no logic}

## 2. Gates

- [ ] 2.1 Run `openspec validate promote-the-orchestrator-lessons-of-december --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. {tokens: 10000} {tier: gate}
  {no-behavior: gate runs; no logic}
