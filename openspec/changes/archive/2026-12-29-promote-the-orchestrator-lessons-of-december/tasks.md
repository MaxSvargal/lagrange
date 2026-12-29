## 1. Lessons

- [x] 1.1 Add lessons 24 to 27 and extend lessons 2, 12, 14, 21 and 22 of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lessons.md` as the proposal lists, each as a rule, a Why in general terms and a How, with no host, account, owner quote or date. Verify `mix test packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs` passes and `mix gatehouse.doc_rules` reports no new finding. {tokens: 20000} {no-behavior: lesson text in the docs}
  {no-behavior: text of a skill reference; no logic}

## 2. Gates

- [x] 2.1 Run `openspec validate promote-the-orchestrator-lessons-of-december --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
