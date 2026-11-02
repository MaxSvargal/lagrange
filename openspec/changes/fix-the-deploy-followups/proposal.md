## Why

The last deploy round left seven small defects. Each one misleads an operator or a developer at the moment they act on what the platform told them.

- The down of `20261101215956_bound_expired_gate_read_across_tenants` creates an index with `concurrently: true` inside the migration's transaction. PostgreSQL refuses with 25001, so that rollback cannot run.
- A whole `:exclusive` claim on a `{:machine, _}` share waits unbounded in `setup_all`. It needs every unit free at once and starves against machine-global lanes until the watchdog halts the lane at 900 s.
- The test watchdog prints "Last thing to start", which names tests that already finished.
- `--tags release_env` is described as environment-only. It also generates secrets, writes the file, runs `platform_db.yml` and stops epmd.
- `mix host.deploy` exits non-zero on any failing status item after a good cutover. An operator reads that as a failed deploy and deploys again, and the second deploy moves `previous` off the release a rollback needs.
- CI's host suite runs tests that execute `sops` and `age`, and the toolchain does not install them.
- A restore generates a missing backup passphrase without a word. The new value cannot read the old copies.
- A plain converge does the same on a host that already holds backups, then overwrites the files that held the old value.
- The accounts generator does the same on a host that has converged. A new encryption key loses stored data, and a new database or Garage key locks the app out.

## What Changes

- The down creates the index in the migration's transaction. The up does not change.
- A whole `:exclusive` claim on a machine-wide share is refused where the module declares it, and again at the claim, naming the share.
- The watchdog reports what each open module is doing now.
- The `release_env` tag's docs say what it runs. The tag does not change.
- `mix host.deploy` separates a failed cutover (exit 1) from a good cutover whose later check failed (exit 3), and tells the operator not to deploy again in the second case.
- `mise.toml` installs `sops` and `age`.
- A restore refuses to generate a backup passphrase, naming each one missing.
- A converge refuses the same where the file that carries the passphrase already exists. A fresh host still generates.
- A converge refuses to generate a row of `lagrange_generated_secrets` marked `irreplaceable` once the release environment exists. Products mark their own rows.

## Impact

- `LagrangeTestKit.Shares`, `LagrangeTestKit.DataCase`, `LagrangeTestKit.Watchdog`
- `Mix.Tasks.Host.Deploy`, `Mix.Tasks.Host.Converge`, `LagrangeHost.Report`
- The `backups` role's `secrets.yml`, `pgbackrest.yml` and `lagrange_backup_secrets`, and a new `lagrange_backup_pgbackrest_conf`
- The `accounts` role's `secrets.yml`, and a new `irreplaceable` column in each product's `lagrange_generated_secrets`
- One engine migration's down, `mise.toml`
- A caller reading `mix host.deploy`'s exit status keeps a non-zero exit in both failure cases.
