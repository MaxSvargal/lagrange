## 1. Cyrillic warns in code, messages follow the setting

- [ ] 1.1 Add `text: [cyrillic: [code: :warn]]` to `Gatehouse.Text` and set it in `.gatehouse.exs`. Verify: `mix test test/gatehouse/text_test.exs` in `packages/gatehouse`.
- [ ] 1.2 Judge messages only under `:forbid` in `Gatehouse.MessageCheck`, approve, land and the mirror's `pre-receive`. Verify: `message_check_test.exs`, `land_messages_test.exs` (gatehouse_openspec and lagrange_loop), `approve_message_test.exs`, `loop_host_msgcheck_hook_test.exs`. Deploy: converge `loop_host` on each mirror host.
- [ ] 1.3 Change "English only" in the lane protocol, reviewer and playbook texts to "English preferred in code, not checked elsewhere".

## 2. The friction report

- [ ] 2.1 Survive a gates module without `steps/1`; list per check refusals, minutes lost and real catches over 14 days. Verify: `mix test test/gatehouse/friction_checks_test.exs test/gatehouse/friction_report_test.exs` in `packages/gatehouse`.

## 3. The register

- [ ] 3.1 Write the register (`design.md`, "Register") and give each warn-class step `warns: :report`. Verify: `mix test test/gates/warn_class_test.exs` in `ops`.
- [ ] 3.2 Merge `tasks.md` conflicts at landing by keeping both sides. {later: docs/agents/later.md needs a merge that keeps one line per task id}

## 4. Noise

- [ ] 4.1 A start refused for a gone change withdraws its runs and items, with no retry. Verify: `mix test test/lagrange/loop/refused_gone_change_test.exs test/lagrange/loop/watch_refusal_test.exs` in `packages/lagrange_loop`.
