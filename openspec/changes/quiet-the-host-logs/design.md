## Context

See proposal.md, Why. The tree read is `server/main` at `7fcecedd18`.

- `roles/base/tasks/journal.yml` caps the journal and the rsyslog files and runs logrotate hourly; its test reads the role files (`packages/lagrange_host/test/base_logrotate_test.exs`).
- No role writes `/etc/pgbouncer/pgbouncer.ini`; the wireguard role only reads its `listen_addr` (`roles/wireguard/tasks/pooler.yml:33`). The `platform` role adds a hardening drop-in to the unit (`pgbouncer-hardening.conf`).
- `roles/backups/templates/product-backup-tls.conf.j2` has no `debug` line, so stunnel logs at its default (notice).
- `roles/objects/templates/garage.service.j2` already sets `Environment=RUST_LOG=warn`; the template says the file is "not in the repository" on the host it was written for.

## Evidence

Measured on production host 130 on 2026-12-06, read only (the proposal's Evidence section holds the figures): disk 119G with 1.7G free, so the three trees and logs this change names are what the disk holds.

## Goals / Non-Goals

**Goals:** the three services write warnings and errors, not a line per connection; a converge proves it.

**Non-Goals:** see proposal.md.

## Decisions

### D1. pgbouncer: two `lineinfile` edits in the databases role, guarded by the file

A task file `pgbouncer_logs.yml`, included from `roles/databases/tasks/main.yml` under tag `databases`, edits `log_connections` and `log_disconnections` in the `[pgbouncer]` section of `/etc/pgbouncer/pgbouncer.ini` with `ansible.builtin.lineinfile` (regexp on the key, `insertafter: '^\[pgbouncer\]'`), only when the file exists (`stat`). A change notifies a reload handler (`systemctl reload pgbouncer`, a reload and not a restart: no client drops). The two values are role defaults (`0`) overridden per host.

The role does not take over the whole file: the ini holds credentials and pool sizes this change does not own. One source of truth for these two keys; the rest stays as found.

### D2. stunnel: one line in the template

`debug = warning` is added to `product-backup-tls.conf.j2`; the existing "Restart the TLS front" handler applies it. `warning` is the lowest verbosity that still names a failed handshake.

### D3. garage: read the running unit back

The unit template stays as it is. A new read-back in the `objects` role runs `systemctl show garage.service -p Environment --value` and fails the converge when `RUST_LOG=warn` is absent, naming the unit. A host whose unit file predates the template is rewritten by the template task already present, and the read-back catches a unit the template did not reach. Tolerance: when the unit does not exist (a host without objects), the read-back is skipped with the role's existing `when`.

### D4. Every setting has a read-back

pgbouncer: `grep -E '^log_(dis)?connections *= *0$'` on the file after the edit, compared with the variables. stunnel: `grep '^debug = warning$'`. garage as D3. A read-back mismatch fails the converge naming the file and key.

### Reuse record

| Candidate | Use |
|---|---|
| `roles/base/tasks/journal.yml` read-back style | adopted: the same assert shape |
| the `Restart the TLS front` handler | adopted: applies the stunnel line |
| the existing garage unit template (`RUST_LOG=warn`) | adopted: kept; only the read-back is new |
| a full managed `pgbouncer.ini` template | rejected: it would own credentials and pool sizes it does not need |
| a rsyslog filter dropping the lines | rejected: the lines are still produced and journaled |

### Enforcement

A role test reads the task files and the template as `base_logrotate_test.exs` does; the converge's read-back tasks are the production check. No host is reached by the tests.

## Risks / Trade-offs

- [pgbouncer.ini has the keys under another section name on an old version] → the `insertafter` anchor is the `[pgbouncer]` header every version has; the read-back fails loud if the value is not found.
- [A debugging session needs connection lines] → two variables.

## Migration Plan

1. Ship; the next converge of each host applies it.
2. Rollback: set the variables to 1 or revert.

## Forward review

### Related changes

- `prune-releases-and-cap-syslog-on-the-host` (approved): the file caps; unchanged by this change.
- `tidy-a-hosts-release-leftovers` (draft, this lane): the other half of the disk hygiene.

### Options

Two-way door: a revert or a variable restores the old behaviour.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Quiet the producers (chosen) | ~60 lines | none | less to read when debugging | ~60 |
| Filter in rsyslog | ~15 lines | still journaled | the journal still fills | ~15 |
| Only rotate (landed) | 0 | the cap is paid 4 times | noise hides signal | 0 |

Switch if: an incident needs the connection lines; set the variables for its duration.

### Load and time budget

One `stat`, two `lineinfile` and three greps per converge; one pgbouncer reload when changed.

### Complexity

O(1).

### Resource bounds

None.

### Recursion and re-entry

`lineinfile` is idempotent; a second converge changes nothing and reloads nothing.

### Failure and degraded mode

A host with no `pgbouncer.ini` skips the pgbouncer task; a failed reload fails the converge with the unit's journal tail, as other handlers do.

### Security and tenancy

No tenant data is read or written. The log settings lower what is recorded; a connection problem is diagnosed by setting the variables to 1 for its duration. The stunnel line does not change the TLS configuration.

### Public interface

Two role variables, `lagrange_pgbouncer_log_connections` and `lagrange_pgbouncer_log_disconnections`; nothing else is exposed.

### Observability

The converge's read-back names the setting that differs; the host's syslog growth is the metric (task 2.1).

### Second and third step

Second: a managed log level per service in one host variable map. Third: alerting on syslog growth (`alerting` role) so a new noisy service is caught the day it appears.

## Decision record

Decided by the orchestrator on 2026-12-06: the garage unit read-back (`RUST_LOG=warn`, S4) stays as written; the coordinator checks the live unit.
