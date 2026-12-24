## 1. The read-only database role

- [x] 1.1 Write `deployment/FR-570/S1` and `S2` first in `packages/lagrange_host/test/loop_host_reader_test.exs`, reading `tasks/reader.yml` and the defaults; red with no task file. Read the loop database's table and column names first and name any table holding a credential column as excluded in the test. Then add `tasks/reader.yml` (group role, grants, member logins, removal with none named), the defaults and the `main.yml` include. Build after task 3.1 of `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` (the operator login). Verify: `cd packages/lagrange_host && mix test test/loop_host_reader_test.exs`. {tokens: 40000}
  Fault-injection: `INSERT` added to the table grants of `reader.yml`
  Caught-by: `deployment/FR-570/S1`

## 2. The narrow pool sudoers

- [x] 2.1 Write `deployment/FR-571/S1` and `S2` first in `packages/lagrange_host/test/loop_host_pool_sudoers_test.exs`, with a stub `getent` and a temp sudoers dir; red with no template or task. Then add `templates/loop-turn.sudoers.j2`, `tasks/pool_sudoers.yml` (own file per pool user, `visudo -cf`, removal when empty, read-only `warn:` scan), the defaults and the `main.yml` include. Verify: `cd packages/lagrange_host && mix test test/loop_host_pool_sudoers_test.exs`, and the rendered file parsed by `visudo -cf`. {tokens: 40000}
  Fault-injection: the template's target loop replaced by a line for `ALL`
  Caught-by: `deployment/FR-571/S1`

## 3. Host

- [ ] 3.1 Person, after the converge of task 4.1 of `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` with 1.1 and 2.1 built prints a `warn:` line for `dev2`: remove `dev2`'s `ALL=(ALL:ALL) NOPASSWD: ALL` line from the sudoers file that holds it (find it with `sudo grep -l dev2 /etc/sudoers.d/*`) and run `gpasswd -d dev2 sudo`, then read back that `sudo -n -l -U dev2` lists only `lagrange-as` lines. {after: 1.1, 2.1} {no-behavior: host step} {tokens: 3000} {tier: standard}
- [ ] 3.2 Person, after 3.1: read back as `dev2` that `psql -d lagrange_loop_dev1 -c "select 1 from items limit 1"` returns a row and `psql -d lagrange_loop_dev1 -c "create table t (a int)"` is refused. {after: 3.1} {no-behavior: host step} {tokens: 2000} {tier: standard}
