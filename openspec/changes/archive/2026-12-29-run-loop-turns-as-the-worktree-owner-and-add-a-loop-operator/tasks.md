## 1. One owner per worktree

- [x] 1.1 Write `deployment/FR-1520/S1` first in `packages/lagrange_host/test/loop_host_turn_owner_test.exs`; red while `lagrange_loop_turn_users` is absent. Then add the var and point `account.yml`'s `lagrange_acct_other` at it. Verify: `cd packages/lagrange_host && mix test test/loop_host_turn_owner_test.exs`. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml -- `lagrange_acct_other` back to `item.user != lagrange_acct.name`
  Caught-by: packages/lagrange_host/test/loop_host_turn_owner_test.exs -- `deployment/FR-1520/S1`

## 2. The repair

- [x] 2.1 Write `deployment/FR-1522/S1` and `S2` first in `packages/lagrange_host/test/loop_host_worktree_owners_test.exs`, with stub `stat` and `chown`; red with no helper. Then add `files/lagrange-worktree-owners` and `tasks/worktree_owners.yml`. Verify: the test file green. {tokens: 30000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-worktree-owners -- `-execdir` replaced by `-exec`
  Caught-by: packages/lagrange_host/test/loop_host_worktree_owners_test.exs -- `deployment/FR-1522/S1`

## 3. The loop operator

- [x] 3.1 Write `deployment/FR-1521/S1` to `S3` first in `packages/lagrange_host/test/loop_host_operator_test.exs`, with a stub `lagrange-as` and `getent`; red with no wrapper, task file or template. Then add `files/lagrange-loopops`, `tasks/operator.yml`, `templates/loop-operator.sudoers.j2`, the defaults and the `main.yml` include and removal, and let `repo.yml` share the checkouts with the loop group when an operator is named. Verify: the test file green, and the rendered sudoers parsed by `visudo -cf`. {after: 2.1} {tokens: 60000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-loopops -- the wrapper's verb list with `approve` added
  Caught-by: packages/lagrange_host/test/loop_host_operator_test.exs -- `deployment/FR-1521/S2`
- [x] 3.2 Note (hotfix 2026-12-04, owner report: a converge drops people's keys): `tasks/operator_keys.yml` writes the operator's keys in the block `# {mark} lagrange_loop_operator_keys` and moves the keys an earlier converge wrote whole into it once, keeping every other line; the accounts role's `account.yml` refuses an account with a login shell and a home under `/home`, or named in `lagrange_persons`, before it changes anything. The text is `scr/001-a-converge-drops-the-keys-people-added.md`. Verify: `cd packages/lagrange_host && mix test --only local_play test/loop_host_operator_keys_test.exs test/accounts_person_guard_test.exs` green on a host the loop_host role has not converged. {tokens: 40000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/operator_keys.yml -- the blockinfile task back to a `copy` of the whole file
  Fault-injection: packages/lagrange_host/priv/ansible/roles/accounts/tasks/account.yml -- the guard's `/home/` clause dropped
  Caught-by: packages/lagrange_host/test/loop_host_operator_keys_test.exs -- `deployment/FR-1521/S3`
  Caught-by: packages/lagrange_host/test/accounts_person_guard_test.exs -- `deployment/FR-013/S2`

## 4. Host

- [x] 4.1 Person: add `lagrange_loop_operator: loopops` and `lagrange_loop_operator_keys` to the dev-server-host inventory, converge `loop_host` on 130.17.17.61, sign the `dev2` account in under `dev1` with the command the converge prints, and read back that `find /home/dev1/loops/_loop/worktrees/*/*/{_build,deps} ! -user dev1` prints nothing. {no-behavior: host step} {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 5. Rehearsals

- [x] 5.1 Note (hotfix 2026-11-29, the train166-1128 rehearsal): a row with `as_user: true` also takes a rehearsal's turns, in slots under the rehearsal root `lagrange-rehearse` clones into (`lagrange_loop_rehearse_dir`, `~/rehearse`), which no task shared, so the turn failed with `EACCES` on `mkdir` in a slot. `repo.yml`'s sharing task now shares that root as it shares the checkouts' directory, making it when missing, and the slot taken for such a run is shared first by `deployment/FR-525` (`share-only-what-drifted-in-a-loop-host-converge`, task 2.1). Verify: `cd packages/lagrange_host && mix test test/loop_host_pool_test.exs` green. {tokens: 15000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- the rehearsal item dropped from the sharing task's loop
  Caught-by: packages/lagrange_host/test/loop_host_pool_test.exs -- `deployment/FR-264/S3`
