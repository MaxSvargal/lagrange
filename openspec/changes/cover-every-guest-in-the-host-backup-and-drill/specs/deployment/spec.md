## ADDED Requirements

### Requirement: `deployment/FR-366` - the host's backup and drill cover every product the host serves

The owner's `backups` role SHALL back up, for every product in
`lagrange_host_products` and every guest in `lagrange_host_guests`,
the product's logical dump, the snapshot of its tenant files (tagged
with its name when the root exists) and the history of its assets
bucket. The restore drill SHALL restore each served product's files
from that product's newest snapshot, sample its assets copy and check
its database in the restored cluster, and SHALL record the result for
each name in `last.json`. The drill SHALL fail, naming the product and
the missing piece, when a served product has no dump newer than 26
hours, has an existing tenant root with no snapshot, or has a bucket
with objects and no copy; a product with no tenant root or no objects
SHALL be recorded as skipped and SHALL NOT fail the drill. `mix
host.converge` SHALL print, before any change, what the owner's backup
will cover for each guest. A host that lists no guest SHALL keep every
rendered file it renders without this change.

#### Scenario: a guest's database, files and assets are in the owner's backup {#deployment/FR-366/S1}
- **GIVEN** a host whose owner is `demo` and whose `lagrange_host_guests` lists `shop`
- **WHEN** the dump script, the files snapshot and the objects prune are rendered
- **THEN** the dump script names `shop`, the snapshot script backs up `/var/lib/shop/tenants` with `--tag shop`, and the objects prune lists `shop`'s assets history

#### Scenario: the guest's retention follows its row {#deployment/FR-366/S2}
- **GIVEN** the same host, with `shop`'s row carrying `backup_retention_days: 10` and the owner's retention 35
- **WHEN** the files prune and the objects prune are rendered
- **THEN** `shop`'s tag and bucket are pruned at 10 days, the owner's at 35, and the clusters keep 35

#### Scenario: a host with no guest renders what it did {#deployment/FR-366/S3}
- **GIVEN** a host whose `lagrange_host_guests` is empty
- **WHEN** the same files are rendered
- **THEN** each equals the file rendered from the base commit

#### Scenario: the drill restores the guest and records it {#deployment/FR-366/S4}
- **GIVEN** a converged host with `shop` as a guest that holds a tenant file, an asset and a row in `shop_prod`
- **WHEN** the restore drill runs
- **THEN** `last.json` holds a `coverage.shop` entry with a restored file, a sampled asset and `shop_prod` present, and `demo`'s entries are unchanged

#### Scenario: a guest that was not covered fails the drill {#deployment/FR-366/S5}
- **GIVEN** a converged host whose `shop` dump is older than 26 hours
- **WHEN** the restore drill runs
- **THEN** it fails naming `shop` and the dump, and the owner's own entries are still recorded

#### Scenario: a guest with nothing to back up passes {#deployment/FR-366/S6}
- **GIVEN** a guest that has not deployed, with no tenant root and an empty bucket
- **WHEN** the files snapshot and the restore drill run
- **THEN** both exit 0, and `coverage.shop` says skipped for files and assets
