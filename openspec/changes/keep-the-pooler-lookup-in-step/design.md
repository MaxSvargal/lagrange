## Context

See proposal.md, Why. On the production host, at pin 76248f37, `/etc/axonn/secrets/pgbouncer_lookup.password` is 33 bytes, 32 characters and a newline. Its trimmed value is the userlist entry. A direct login as `lagrange_pgbouncer_lookup` with the trimmed value fails, and with the newline it succeeds. PgBouncer logs about 3000 `password authentication failed for user "lagrange_pgbouncer_lookup"` an hour. The provisioner role logs in both directly and through PgBouncer.

`pgbouncer.ini.j2` routes `*` to `127.0.0.1:{{ lagrange_tenant_pool_port }}`, with `auth_user` the lookup role and `auth_dbname = postgres`. PgBouncer logs in there as the lookup role with its userlist value, then runs `auth_query` for the sandbox role. A failed lookup login fails every sandbox role.

`postgresql_user` cannot compare a cleartext password with a stored SCRAM verifier, so it sets the password on every run it is allowed to. That is why both roles pass `no_password_changes` outside a restore, and why the role never corrects a wrong value.

## Goals / Non-Goals

**Goals:**
- The lookup role's password is the value PgBouncer presents, on a new host and on a host already wrong.
- A converge on a host in step reports no change, and `--check` shows the repair without making it.

**Non-Goals:**
- A check through PgBouncer with a sandbox role. The converge holds no sandbox role's password. The upstream login is the step that fails, and it is checked at PgBouncer's own address with its own value.

## Decisions

The login is the comparison. `postgresql_ping` logs in as the lookup role at `lagrange_pgb_upstream_host` and the tenant port with the trimmed value. `is_available` false marks the read changed, and `postgresql_user` then runs with `no_password_changes` false. The read runs in check mode, so `--check` reports the pending change, and `postgresql_user` does not run there. Reading `pg_authid.rolpassword` and verifying the SCRAM verifier in the converge was rejected: it reimplements the server's check, and needs the superuser where the login needs nothing.

The first read sets `failed_when: false`, so a host without the driver in check mode reports a pending change rather than an error. The second read and its assert carry the failure. The assert sits outside the `no_log` block, so its message is shown, and it names no password.

`lagrange_pgb_upstream_host` is the one source for PgBouncer's `[databases]` host and the login's host. The rendered `pgbouncer.ini` is unchanged.

The provisioner takes the same repair. `tasks/login.yml` holds the read, the conditional set and the read-back, parameterised by role, secret file and role flags, and `provisioner.yml` and `pgbouncer_lookup.yml` each import it. A host whose provisioner holds the secret file's newline is repaired at its next converge, and a host in step sees the read and nothing else. `import_tasks` rather than `include_tasks`, so the `databases` tag on the parent import reaches the repair's tasks.

Enforcement: `packages/lagrange_hosting/test/lagrange/hosting/pooler_lookup_role_test.exs` converges `pgbouncer_lookup.yml` and the real `userlist.txt.j2` against a stub `community.postgresql` over a directory of role files. Its `postgresql_ping` logs in only at `127.0.0.1` and the tenant port, and its `postgresql_user` sets a password on every run it is allowed to, as the real module does. Each test fails if a password reaches the converge's output. On a VM, the proof is `molecule/sandbox_databases`: its prepare step stages both roles with the secret file's newline, its idempotence step is the second converge, and its verify step logs in as the provisioner directly and through PgBouncer and as a `sandbox_` role through PgBouncer. `test/lagrange/hosting/sandbox_databases_molecule_test.exs` runs it through `LagrangeHost.Molecule.run/3` under `--only integration_docker`.

## Reuse record

- `community.postgresql.postgresql_ping` 3.12.0, the pinned collection. It returns `is_available` and does not fail on a refused login. Adopted.
- The grants read in `pgbouncer_lookup.yml`, a read whose `changed_when` marks the write that follows. Adopted for the login read.
- `userlist.txt.j2`'s `b64decode | trim`, and the `trim` every secret file reader applies (`escrow/collect.yml`, `platform/release_env.yml`, `objects/main.yml`). Adopted as the value.
- `LagrangeHost.MaskedServicesTest`'s converge through `uvx ansible-core` with stubs on the controller. Adopted for the test, with a stub collection in place of a stub on `PATH`.
- `psql` with `PGPASSWORD` through `ansible.builtin.command`. Rejected: no role in the tree runs `psql`, and the password would sit in an environment block.

## Risks / Trade-offs

- [The tenant cluster is down at the first read] → The repair sets the password over the unix socket, which also fails, or the read-back fails. The converge fails either way, and no wrong value is written.
- [The pooler's upstream login is not password-checked] → The read always succeeds and the repair never runs. PgBouncer's failures on production show the tenant cluster checks it.

## Migration Plan

A host takes the repair at its next converge. `mix host.converge --check` first shows `Does it log in where pgbouncer does, with what pgbouncer presents, as lagrange_pgbouncer_lookup` as changed. After the converge, PgBouncer's `password authentication failed` lines for the lookup role stop, and a sandbox logs in. Rollback is the previous pin; the role keeps the trimmed password, which the previous pin's userlist also presents.
