## 1. The loop checkout on its row's branch (`deployment/FR-253`)

- [ ] 1.1 Replace `git checkout --detach "$want"` in the step "A clean checkout is fetched and put on the row's branch at the mirror's" of `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` with `git checkout -B "$branch" --track "$up"`, after the `refs/kept/` save (`deployment/FR-523`), and keep a checkout whose local row branch holds a commit the mirror lacks by patch, named. Write `deployment/FR-253/S9` in `packages/lagrange_host/test/loop_host_checkouts_test.exs` (running the step's script, so it runs on a converged host too) and turn the detached assertions of `loop_host_checkouts_mirror_test.exs` into on-branch ones. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_checkouts_test.exs test/loop_host_checkouts_mirror_test.exs`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- `git checkout --quiet --detach "$want"` put back in place of `-B "$branch" --track "$up"`
  Caught-by: packages/lagrange_host/test/loop_host_checkouts_test.exs -- `deployment/FR-253/S9` (`git symbolic-ref HEAD` fails on the detached checkout)

## 2. The alert (`deployment/FR-2767`)

- [ ] 2.1 Add `loopcheckouts` to `lagrange-health-units` (one `checkout-ACCOUNT.txt` per account), `LAGRANGE_LOOP_BRANCHES` to `templates/lagrange-health.service.j2`, and `Lagrange.Loop.HealthPass.LoopCheckout` wired into `Lagrange.Loop.HealthPass`; S1 in `packages/lagrange_host/test/loop_host_health_loop_checkout_test.exs`, S2 in `packages/lagrange_loop/test/lagrange/loop/health_pass/loop_checkout_test.exs`. {tokens: 25000} {tier: standard}
  Verify: both files green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the `off` test of `loopcheckouts` compares HEAD with itself
  Caught-by: packages/lagrange_host/test/loop_host_health_loop_checkout_test.exs -- `deployment/FR-2767/S1` (no `off PATH detached main` line)

## 3. The refusal (`coding-loop/FR-2768`)

- [ ] 3.1 Add `Lagrange.Loop.Watch.mark_root/1` (called when `mix lagrange.loop watch` starts its ticks) and `commit_refusal/2`, called first by `FileHold.hold/4`, `FileHold.unhold/3` and the `approve` command; S1 and S2 in `packages/lagrange_loop/test/lagrange/loop/watch_root_commit_test.exs`. {tokens: 20000} {tier: standard}
  Verify: that file and `file_hold_command_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/file_hold.ex -- the `Watch.commit_refusal/2` call dropped from `hold/4`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_root_commit_test.exs -- `coding-loop/FR-2768/S1` and `S2` (the hold commits)
