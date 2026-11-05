## Why

Since PgBouncer restarted on the production host at 2026-11-02 22:07 UTC, every sandbox's database login fails. PgBouncer presents the lookup password trimmed, as `userlist.txt.j2` writes it, and the tenant cluster holds it with the secret file's trailing newline, because `pgbouncer_lookup.yml` set the role from the untrimmed file. A converge sets no password outside a restore, so it never corrects the role.

## What Changes

- The lookup role and the provisioner role take the trimmed secret file value, the one `userlist.txt` presents.
- A converge logs in as the lookup role, and as the provisioner role, at PgBouncer's upstream address with that value. It sets a role's password only when its login fails, and `--check` reports that as a pending change. One task file, `tasks/login.yml`, holds the repair, and both roles' task files import it.
- After the converge the same login must succeed, or the converge fails naming the role, the address and the secret file.
- PgBouncer's `[databases]` line and the login read one variable for the upstream address.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-218`.

## Non-Goals

- Changing how a product generates a secret. Axonn's `cut -c1-32` writes the newline, and every reader of a secret file trims it.
- Restarting PgBouncer. The userlist does not change, and PgBouncer retries the upstream login on its own.

## Impact

- `lagrange_hosting`'s `sandbox_databases` role: `tasks/login.yml`, `tasks/pgbouncer_lookup.yml`, `tasks/provisioner.yml`, `templates/pgbouncer.ini.j2` and `defaults/main.yml`, and its `molecule/sandbox_databases` scenario.
- A host whose lookup or provisioner role holds another password is repaired at its next converge. A host in step sees no change.

## Consumers

- Axonn runs the pooler on the shared host. `ops/ansible/inventory/group_vars/all/product.yml` generates `pgbouncer_lookup.password` with a trailing newline, and its sandboxes cannot log in until the repair runs.
- Reelsberry takes the same role when it joins the shared host.

Cost: two read tasks and one assert in one role, and one default.
Escape hatch: a product sets `lagrange_pgb_upstream_host` when its tenant cluster listens elsewhere.
