## 1. Characterize first

- [ ] 1.1 Write `packages/lagrange_storage/test/mix/tasks/lagrange_storage_upgrade_test.exs` with `Igniter.Test.test_project/1`: a product config under `:lagrange_platform` for `Lagrange.Storage.Objects` moves to `:lagrange_storage` across `5313d8e7`, and a second run changes nothing. Verify it passes on `main`. {tokens: 30000}
  Fault-injection plan: make `move_config/3` keep the old key; the test fails.
- [ ] 1.2 Write the same test for `lagrange_billing.upgrade` and one for `remove_config/2` in `packages/lagrange_kernel/test/lagrange/product/upgrade/config_steps_test.exs`. Verify both pass on `main`. {tokens: 25000}
  Fault-injection plan: make `drop_key` return the config unchanged; the `remove_config` test fails.

## 2. Split without changing

- [ ] 2.1 Record the baseline: run the upgrade tests of `lagrange_kernel`, `lagrange_web_kit`, `lagrange_storage`, `lagrange_billing` and `lagrange_model_access` (`git ls-files 'packages/*/test/**/*upgrade*'`) and keep the counts. Verify: the counts are in the commit message. {no-behavior: a recorded baseline} {tier: standard}
- [ ] 2.2 Move the kernel's dated steps of design "Target interface" (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:460-1105` and the helpers only they use) verbatim into `packages/lagrange_kernel/lib/lagrange/product/upgrade/kernel.ex` as `Lagrange.Product.Upgrade.Kernel`, and point `lagrange_kernel.upgrade.ex` and `upgrade/connection.ex` at it. Verify the counts of 2.1 and `git diff --stat main -- 'packages/*/test'` showing only task 1's files. {tokens: 50000}
  Fault-injection plan: drop `declare_locales/1` from the kernel task's step list; `upgrade/declare_locales_test.exs` fails.
- [ ] 2.3 Tag `Lagrange.Product.Upgrade` `@moduledoc tier: :extension`, add the `step()` type and the `@spec`s by design "Target interface", copied from the code's arities. Verify `mix compile --warnings-as-errors` in `packages/lagrange_kernel`, `git grep -n -E "Lagrange\.(Accounts|Platform|Product\b)|Gettext" packages/lagrange_kernel/lib/lagrange/product/upgrade.ex` prints nothing, and the counts of 2.1. {tokens: 20000}
  Fault-injection plan: leave `use Gettext` in `upgrade.ex`; the grep prints it.
- [ ] 2.4 Regenerate `packages/lagrange_kernel/api.snapshot` with `mix gatehouse.api --write` and check that only `Lagrange.Product.Upgrade` and `Lagrange.Product.Upgrade.Kernel` rows changed. Verify `mix gatehouse.api` and `mix gatehouse.surface`. {tokens: 10000}
  Fault-injection plan: tag `Upgrade.Kernel` `:public`; the surface check reports a new published module.

## 3. Gates

- [ ] 3.1 Run `mix xref graph --source lib/lagrange/product/upgrade.ex --sink lib/lagrange/product/upgrade/kernel.ex` in `packages/lagrange_kernel` (no path), then `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate split-the-upgrade-step-interface-from-the-kernels-steps --strict`. Verify all green. {no-behavior: gate runs} {tier: standard}
