## ADDED Requirements

### Requirement: `deployment/FR-2045` — a converged host's pooler, TLS front and object store log warnings, not connections

A converge SHALL set pgbouncer's `log_connections` and `log_disconnections` to the host's variables (default 0), SHALL set the backup TLS front's `debug` to `warning`, and SHALL leave the object store's unit with `RUST_LOG=warn`. Each setting SHALL be read back from the file or unit that holds it, and a value that differs SHALL fail the converge naming the setting. A host without `/etc/pgbouncer/pgbouncer.ini` SHALL skip the pgbouncer setting.

#### Scenario: pgbouncer's connection lines are off by default {#deployment/FR-2045/S1}
- **GIVEN** a host whose `pgbouncer.ini` has `log_connections = 1`
- **WHEN** the databases role runs with the defaults
- **THEN** the file holds `log_connections = 0` and `log_disconnections = 0`, and pgbouncer is reloaded, not restarted

#### Scenario: a host can turn them on {#deployment/FR-2045/S2}
- **GIVEN** `lagrange_pgbouncer_log_connections: 1`
- **WHEN** the role runs
- **THEN** the file holds `log_connections = 1`

#### Scenario: stunnel logs at warning {#deployment/FR-2045/S3}
- **WHEN** the backups role renders the TLS front's configuration
- **THEN** it holds the line `debug = warning`

#### Scenario: a wrong live value fails the converge {#deployment/FR-2045/S4}
- **GIVEN** a running garage unit whose environment lacks `RUST_LOG=warn`
- **WHEN** the objects role's read-back runs
- **THEN** the converge fails naming `garage.service` and `RUST_LOG`
