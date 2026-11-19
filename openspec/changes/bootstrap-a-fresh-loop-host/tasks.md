## 1. Role and bootstrap

- [x] 1.1 Seed an empty mirror from the row's `seed` checkout in `tasks/mirrors.yml`, receiving as the mirror owner over ssh and by path on a local connection. Verify `deployment/FR-436/S1`.
  Verify: `mix test packages/lagrange_host/test/loop_host_mirrors_test.exs --include local_play` (8 passed).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml -- the seed push task removed, so the mirror stays empty
  Caught-by: packages/lagrange_host/test/loop_host_mirrors_test.exs -- "an empty seeded mirror gets the seed ref as its branch, a filled one is left alone"
- [x] 1.2 Give `bootstrap.sh` the loop-host path: admin from the inventory, no release, `mix host.converge` after the account is proven. Verify `deployment/FR-437/S1`.
  Verify: `mix test packages/lagrange_host/test/bootstrap_test.exs --include local_play` (5 passed).
  Fault-injection: packages/lagrange_host/priv/bin/bootstrap.sh -- the loop-host branch removed, so the run stops on the missing release
  Caught-by: packages/lagrange_host/test/bootstrap_test.exs -- "a loop host gets its inventory account and a converge from the workstation"
- [x] 1.3 Install the pinned agent CLI as the owner in `tasks/account.yml` when absent. Verify `deployment/FR-438/S1`.
  Verify: `mix test packages/lagrange_host/test/loop_agent_cli_test.exs --include local_play` (1 passed).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml -- `creates:` dropped, so every converge reinstalls
  Caught-by: packages/lagrange_host/test/loop_agent_cli_test.exs -- "an owner without the CLI gets it at the pin as itself, and a second converge installs nothing"
- [x] 1.4 Add `lagrange_loop` to the deps `mix lagrange_gen.install` gives a product. Verify `deployment/FR-440/S1`. Axonn and Reelsberry, set up before this, declare it in their own changes.
  Verify: `mix test packages/lagrange_gen/test/mix/lagrange_gen_install_test.exs` (10 passed).
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex -- the `lagrange_loop` add_dep removed
  Caught-by: packages/lagrange_gen/test/mix/lagrange_gen_install_test.exs -- "a product gets the loop package beside the gates, so a loop host can run its setup"

## 2. Real host

- [x] 2.1 Converge 217.194.148.240 from `loop-host-217` with these tasks, then converge again and run `mix host.probe --loop`. Verify the second converge reports no change and no probe row is `fail` besides the CLI sign-in. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 1.3}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate bootstrap-a-fresh-loop-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
