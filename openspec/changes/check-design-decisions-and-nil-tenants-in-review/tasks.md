## 1. Review checklist (`coding-loop/FR-2178`)

- [ ] 1.1 {tier: standard} {tokens: 35000} Write `coding-loop/FR-2178/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/finish_design_checklist_test.exs`, over a temporary change whose task 1.1 cites D1 and whose diff adds a `tenant_id` field; then in `packages/lagrange_loop/lib/lagrange/loop/finish.ex` name `design.md` in the prompt, list cited decisions and changed tenant fields (`openspec: [tenant_fields:]`, default `["tenant_id"]`) as subjects beside those of `coding-loop/FR-1630`, and turn `departed`, `missing`, unanswered and non-accepted `scr` answers into blocking findings.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish.ex -- a `departed` answer counted as met.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_design_checklist_test.exs -- `coding-loop/FR-2178/S1` (the change is archived).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish.ex -- tenant fields left out of the subjects.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_design_checklist_test.exs -- `coding-loop/FR-2178/S2` (no finding).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/finish_design_checklist_test.exs` green.

- [x] 1.2 {no-behavior: skill prose; no logic} {tier: mechanical} Add the design-decision and nil-tenant items to section 2 of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate check-design-decisions-and-nil-tenants-in-review --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
