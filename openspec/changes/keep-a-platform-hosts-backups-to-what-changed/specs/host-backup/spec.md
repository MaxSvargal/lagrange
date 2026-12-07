## ADDED Requirements

### Requirement: `deployment/FR-2218` - a backed-up cluster archives compressed WAL and backs up changed blocks

With backups on, each cluster's configuration SHALL set `wal_compression = zstd`, and `pgbackrest.conf` SHALL set `repo1-bundle=y` and `repo1-block=y`. With backups off, the cluster configuration SHALL NOT set `wal_compression`.

#### Scenario: a cluster with backups compresses its WAL {#deployment/FR-2218/S1}
- **GIVEN** a host with backups on and one with backups off
- **WHEN** the databases role renders a cluster's configuration
- **THEN** the first holds `wal_compression = zstd` and the second sets no `wal_compression`

#### Scenario: a differential stores changed blocks {#deployment/FR-2218/S2}
- **GIVEN** a host with backups on
- **WHEN** the backups role renders `pgbackrest.conf`
- **THEN** its `[global]` section holds `repo1-bundle=y` and `repo1-block=y`
