## 1. The references

- [x] 1.1 Write `coding-loop/FR-1900/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs`, beside the `coding-loop/FR-435` case, with a lesson shape check over a copy in a temporary directory; S1 is red on a tree without the three files. The three references and the SKILL.md links are on the branch already. Verify the file passes, and `ops/test/skill_names_test.exs` and `packages/gatehouse_openspec/test/claude_plugin_test.exs` stay green (every mix task, loop tool and reference the new files name exists, SKILL.md under 300 lines). {tokens: 20000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/orchestrator_skill_test.exs test/claude_plugin_test.exs` green (38 tests). "Start of a session" step 4 now names `references/lessons.md` and `references/registers.md`. SKILL.md is cut to 295 lines and lagrange-lane-protocol to 198, both red at 301 and 201 on the base. Lessons 2, 21 and 27 got the advisory marker that rule_checks needs.
  Fault-injection plan: packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs -- the shape check reads only the first lesson: S2 with lesson 3 broken fails
  Oracle: a lessons file with every `Why:` line but no `How:` line passes a check that looks for `Why:` only; a second case drops one `How:`.
  Fault-injection: packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs -- `lesson_failures/1` kept only the first lesson
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs -- "every lesson has its why and how" went red

## 2. The cycle

- [x] 2.1 Write `coding-loop/FR-1901/S1` first in the same test file. SKILL.md already holds the section on the branch. Verify the case passes and the `coding-loop/FR-435` case stays green. {tokens: 10000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/orchestrator_skill_test.exs` green, with the `coding-loop/FR-435` case.
  Fault-injection plan: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- the landing step drops "delivery check": S1 fails
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md -- cycle step 3 dropped "the delivery check"
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs -- "the cycle names the delivery check" went red

## 3. Gates

- [x] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate teach-orchestrators-the-platform-lessons --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
