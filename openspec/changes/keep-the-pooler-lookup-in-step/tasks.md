## 1. The lookup role holds what PgBouncer presents

- [x] 1.1 Set the lookup role from the trimmed secret file value, and set its password only when a login at PgBouncer's upstream address with that value fails (`deployment/FR-218` S1, S2). Verify with `packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs`; oracle: a role holding the value and its newline holds the userlist's value after one converge, a second converge reports `changed=0` and sets nothing, and `--check` reports `changed=1` and sets nothing.
      Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_databases/tasks/pgbouncer_lookup.yml -- dropped `| trim` from `lagrange_pgb_lookup_value`
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs -- "a lookup role holding the secret file's newline is repaired to what pgbouncer presents"
      Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_databases/tasks/pgbouncer_lookup.yml -- dropped `or lagrange_pgb_lookup_login is changed` from `no_password_changes`, as before this change
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs -- "a lookup role holding the secret file's newline is repaired to what pgbouncer presents"
      Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_databases/tasks/pgbouncer_lookup.yml -- `no_password_changes: false`, so every converge sets the password
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs -- "a converge after the repair changes nothing and sets no password"
- [x] 1.2 Fail the converge when the lookup role still cannot log in after it (`deployment/FR-218` S3). Verify with the same test file; oracle: a cluster that ignores the password change fails at the read-back, naming the role and `127.0.0.1:<port>`.
      Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_databases/tasks/pgbouncer_lookup.yml -- the read-back asserted `true`
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs -- "the converge fails while the lookup role still cannot log in"
- [x] 1.3 Trim the provisioner role's value as the userlist does. Verify that `provisioner.yml` and `userlist.txt.j2` read the same expression.
      Fault-injection: none recorded; no test converges `provisioner.yml`
- [x] 1.4 Repair the provisioner role's login as the lookup role's: move the read, the conditional set and the read-back into `tasks/login.yml`, and import it from `provisioner.yml` and `pgbouncer_lookup.yml` (`deployment/FR-218` S1, S2). Verify with `packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs`, which now converges both files; oracle: a provisioner holding the value and its newline holds the userlist's value after one converge, and a second converge reports `changed=0` and sets nothing.
      Fault-injection: packages/lagrange_hosting/priv/ansible/roles/sandbox_databases/tasks/provisioner.yml -- restored as on main, setting the provisioner only on a restore
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs -- "a provisioner role holding the secret file's newline is repaired to what pgbouncer presents"

## 2. On a VM and on the host

- [ ] 2.1 Add a `sandbox_databases` Molecule scenario beside `gateway` in `packages/lagrange_hosting/priv/ansible/molecule/`. Its prepare step creates the tenant cluster and the lookup and provisioner roles with their secret files' values and newlines. Its verify step logs in as the provisioner directly and through PgBouncer on 6432, and as a `sandbox_` role through PgBouncer (`deployment/FR-218` S1), and its idempotence step, the second converge, reports `changed=0` (S2). Run it with `mix test --only integration_docker test/lagrange/hosting/sandbox_databases_molecule_test.exs` in `packages/lagrange_hosting`. Done when the scenario passes, and fails with 1.1's first fault.
- [ ] 2.2 On the production host, run `mix host.converge --check` and read the lookup login as the one pending change, then converge. Done when PgBouncer logs no `password authentication failed` for the lookup role after the converge and a sandbox reaches its database.
