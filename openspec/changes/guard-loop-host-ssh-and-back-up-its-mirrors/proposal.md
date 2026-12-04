## Why

Owner, 2026-12-04 (in chat, translated: "Run them all"): harden the loop hosts' SSH and back up what only one host holds.

- Root on the loop host 130 is tried from 102.88.137.80 about every 3 minutes. 130 runs fail2ban from the Ubuntu package with its defaults (`/etc/fail2ban/jail.d/defaults-debian.conf`: the `sshd` jail, 5 failures in 10 minutes), so an attacker that tries once every 3 minutes is never banned. No role manages it.
- The hardening drop-in of the `access` role (`packages/lagrange_host/priv/ansible/roles/access/files/00-product-hardening.conf`, `deployment/FR-013`) denies root and passwords but lets every account with a key in: a key left on a forgotten account is a way in.
- 130 holds the only copies of the RESHER and Lagrange mirrors under `/srv/git` and the loop's Postgres. The `backups` role backs up a product host (restic, pgBackRest); the loop play runs no backup at all (`packages/lagrange_host/priv/ansible/roles/roles.exs`, `loop:`).

## What Changes

- **A brute-force guard for sshd (`deployment/FR-2023`).** The `access` role installs fail2ban and a jail `/etc/fail2ban/jail.d/lagrange-sshd.local`: 3 failures in a day ban the address for an hour, doubled on each repeat up to 4 weeks. Loopback, every host of the fleet file and `lagrange_ssh_guard_allow` (the operator's addresses, a host variable) are never banned. The fleet's derived values gain `addresses`, every fleet host's address.
- **`AllowUsers` in the hardening drop-in (`deployment/FR-2024`).** On a loop host, or a host that sets `lagrange_ssh_extra_users`, the drop-in names the converge's own login, the loop owner, the loop operator, the agent accounts and `lagrange_ssh_extra_users`; root never. Before it writes the drop-in the converge prints what AllowUsers gains and loses, and refuses, changing nothing, when an account holding an authorized key under `/home` would be left out. `sshd -t` validates the drop-in before it replaces the old one.
- **A daily backup of the host's mirrors and Postgres (`deployment/FR-2025`, `deployment/FR-2026`).** A new `host_backup` role in the loop play installs `lagrange-host-backup`, a root service and a daily timer. Each run sends a verified `git bundle` of every bare repository under the mirror root and a `pg_dump -Fc` of every database (checked with `pg_restore --list`) plus `pg_dumpall --globals-only` to `lagrange_host_backup_target` (`user@host:/path`, a host variable), one directory per day, checked there against `SHA256SUMS`, newest 7 days kept, and writes one JSON event per run. The converge makes the SSH key once and prints the line the target must authorize. Without a target the role installs nothing and says which variable to set.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-hardening`: `deployment/FR-2023`, `deployment/FR-2024` (added), beside `deployment/FR-013`.
- `host-backup`: `deployment/FR-2025`, `deployment/FR-2026` (added).

## Non-Goals

- Converging any host: the orchestrator converges after landing and sets the host variables in the host repository (for 130: `lagrange_ssh_extra_users`, `lagrange_host_backup_target: loop@217.194.148.240:/srv/backup/130`, `lagrange_ssh_guard_allow`).
- Authorizing the backup key on the target and restricting it there: a person's act on the target host.
- Restoring from the backup: the run checks each file can be read back; a restore drill stays with the product `backups` role.
- A second Postgres cluster on another port: the run dumps the default cluster only.
- The sshd keyword precedence of `make-the-hardened-sshd-values-win-the-first-read` (draft): this change adds one line to the same drop-in and leaves that work to it.

## Metric

- 130: an address that fails 3 times in a day is banned (today: never at one try per 3 minutes); the mirrors and databases exist on a second host, at most a day old.

## Impact

- `packages/lagrange_host`: the `access` role (two task files, two templates, defaults, handlers), the new `host_backup` role and its script, `roles.exs` (the loop play), `LagrangeHost.Fleet.derive/2` (`addresses`).
- Tests: `packages/lagrange_host/test/access_ssh_guard_test.exs`, `host_backup_test.exs`, `host_backup_role_test.exs` (new); `host_plays_test.exs` and `role_dest_dirs_test.exs` follow the loop play's new role and the fail2ban directory.
