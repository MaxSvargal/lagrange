## 1. Refuse and alert (`gates/FR-2001`, `deployment/FR-9355`, `coding-loop/FR-10243`)

- [x] 1.1 Add `Gatehouse.Config.check/1` and the step `settings` (`paths: [".gatehouse.exs"]`), list it in the product preset's precommit; write `gates/FR-2001/S1` in `packages/gatehouse/test/gatehouse/settings_step_test.exs` and `S2` in `packages/lagrange_loop/test/lagrange/loop/settings_unreadable_test.exs`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/config.ex -- `check/1` skips `read/1`
  Caught-by: packages/gatehouse/test/gatehouse/settings_step_test.exs -- S1 got `:ok`; packages/lagrange_loop/test/lagrange/loop/settings_unreadable_test.exs -- S2 got `:ok` (seat 4, 2026-12-19)
- [x] 1.2 Load a changed `.gatehouse.exs` of `main` in `lagrange-msgcheck-pre-receive` with the libraries `lagrange-settings-check` names, which `mirrors.yml` writes for each row with a loop checkout; write `deployment/FR-9355/S1` and `S2` in `packages/lagrange_host/test/loop_host_settings_hook_test.exs`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive -- the refusal branch returns 1
  Caught-by: packages/lagrange_host/test/loop_host_settings_hook_test.exs -- S1 push exited 0 (seat 4, 2026-12-19)
- [x] 1.3 Open the `settings-unreadable:<repo>` item in `Lagrange.Loop.Pin.settings/3` and close it in `settled/1`; write `coding-loop/FR-10243/S1` in `packages/lagrange_loop/test/lagrange/loop/settings_unreadable_test.exs`. {tokens: 10000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- `settings/3` does not call `unreadable/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settings_unreadable_test.exs -- S1 found no item (seat 4, 2026-12-19)

## 2. Gates and rollout

- [x] 2.1 {no-behavior: gate runs} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate refuse-loop-settings-the-loop-cannot-read --strict` and the precommit gate. Verify each exits 0. {tokens: 8000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 2.2 {no-behavior: a converge} {needs: host 178} Converge `loop_host` on 178 and read `lagrange-settings-check` in `/srv/git/resher.git`; push a refused `.gatehouse.exs` to a scratch branch of `main` on a test mirror and read the refusal. {tokens: 5000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
