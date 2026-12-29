## 1. Cyrillic warns in code, messages follow the setting

- [x] 1.1 Add `text: [cyrillic: [code: :warn]]` to `Gatehouse.Text` and set it in `.gatehouse.exs`. Verify: `mix test test/gatehouse/text_test.exs` in `packages/gatehouse`. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex:118 -- code-path Cyrillic findings set advisory: false
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs:146 -- code: :warn warns on code paths alone and blocks nothing
- [x] 1.2 Judge messages only under `:forbid` in `Gatehouse.MessageCheck`, approve, land and the mirror's `pre-receive`. Verify: `message_check_test.exs`, `land_messages_test.exs` (gatehouse_openspec and lagrange_loop), `approve_message_test.exs`, `loop_host_msgcheck_hook_test.exs`. Deploy: converge `loop_host` on each mirror host. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/message_check.ex:84 -- forbids?/1 true under every setting
  Caught-by: packages/gatehouse/test/gatehouse/message_check_test.exs:82 -- without cyrillic: :forbid no message is judged
- [x] 1.3 {no-behavior: doc texts only} Change "English only" in the lane protocol, reviewer and playbook texts to "English preferred in code, not checked elsewhere". {tier: standard}

## 2. The friction report

- [x] 2.1 Survive a gates module without `steps/1`; list per check refusals, minutes lost and real catches over 14 days. Verify: `mix test test/gatehouse/friction_checks_test.exs test/gatehouse/friction_report_test.exs` in `packages/gatehouse`. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/report.ex:290 -- declared_steps/2 calls steps/1 on every gates module
  Caught-by: packages/gatehouse/test/gatehouse/friction_checks_test.exs:56 -- a gates module without steps/1 does not crash the report

## 3. The register

- [x] 3.1 Write the register (`design.md`, "Register") and give each warn-class step `warns: :report`. Verify: `mix test test/gates/warn_class_test.exs` in `ops`. {tier: standard}
  Fault-injection: ops/lib/gates.ex:164 -- steps/1 ignores the @warns register
  Caught-by: ops/test/gates/warn_class_test.exs:8 -- each warn-class step of precommit and prepush is a standing report
- [x] 3.2 Merge `tasks.md` conflicts at landing by keeping both sides. {tier: standard} {no-behavior: moved to docs/agents/later.md}

## 4. Noise

- [x] 4.1 A start refused for a gone change withdraws its runs and items, with no retry. Verify: `mix test test/lagrange/loop/refused_gone_change_test.exs test/lagrange/loop/watch_refusal_test.exs` in `packages/lagrange_loop`. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:364 -- withdraw_gone/2 withdraws nothing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/refused_gone_change_test.exs:46 -- a gone change's runs and items end at once and the watch does not retry it
