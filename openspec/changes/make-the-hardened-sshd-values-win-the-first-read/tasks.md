## 1. The guard and the edit

- [ ] 1.1 Write `deployment/FR-573/S1` and `S2` first in `packages/lagrange_host/test/access_sshd_first_value_test.exs` as `:local_play` cases that run the role's `sshd.yml` with `lagrange_sshd_config`, `lagrange_sshd_config_dir` and the account lookups pointed at a temporary tree; red on the base, where no guard exists. Then add the `lagrange_sudo_groups` default and the guard tasks to `tasks/sshd.yml` by design D4, before the drop-in copy. Verify: `cd packages/lagrange_host && mix test --include local_play test/access_sshd_first_value_test.exs` green for S1 and S2. Fault-injection plan: count `root` among the accounts; S1 passes the guard and fails. Oracle: reading only `~/.ssh/authorized_keys` and not the path `sshd -T -C` names passes S1 and S2 and fails the persons-role companion case in S2 whose keys sit under another `AuthorizedKeysFile`. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml -- the `root` exclusion dropped from the account list
  Caught-by: deployment/FR-573/S1
- [ ] 1.2 Write `deployment/FR-572/S1` to `S4` first in the same file; red on the base, where the lines are not touched. Then add `lagrange_sshd_config` and `lagrange_sshd_config_dir` to `defaults/main.yml` and the `find` and `replace` tasks to `tasks/sshd.yml` by design D1 to D3, before the drop-in copy and notifying `Reload ssh`. Verify S1 to S4, `deployment/FR-477/S2` and the existing host tests. Fault-injection plan: drop `before:` from the `replace`; S2's `Match` line is commented and S2 fails. Oracle: `lineinfile` with a keyword regexp comments the first match only and leaves `sshd_config` line 45, which S1 names. {tokens: 60000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml -- `before: '^\s*Match\s'` removed from the `replace` task
  Caught-by: deployment/FR-572/S2
- [ ] 1.3 In the same file, a second fault for S3 and S4: remove `validate:` and `backup:` from the `replace` task. Verify S3 and S4 red on that fault, green restored. Oracle: a test that checks for the backup by name rather than by content passes with an empty backup file. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml -- `validate: sshd -t -f %s` removed from the `replace` task
  Caught-by: deployment/FR-572/S4

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate make-the-hardened-sshd-values-win-the-first-read --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
