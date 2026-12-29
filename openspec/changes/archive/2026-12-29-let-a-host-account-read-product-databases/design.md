## Context

`axonn-prod` serves `axonn_prod` (owner `axonn_app`) and `axonn_staging` (owner `axonnstage`) from the `platform` cluster on 5432, with `local all all peer` in `pg_hba.conf`. The loop host already has a read-only group role for its loop database (`deployment/FR-570`, `loop_host/tasks/reader.yml`); this follows its shape for product databases.

## Decisions

- **D1 Peer login per account, no group role.** A reader is one person reading named databases; the grants go to their login. A group role would add a second object to drop for no gain.
- **D2 Default privileges for the database owner.** Tables come from migrations run as the database owner (`pg_database.datdba`), so `ALTER DEFAULT PRIVILEGES FOR ROLE <owner>` keeps new tables readable. The owner is read from the host, never named in the inventory.
- **D3 Read-only twice.** SELECT only is the guard; `default_transaction_read_only = on` makes a mistaken write fail early with a clear message even where a later grant widens.
- **D4 Tolerate what is missing.** The `databases` role runs before the platform role makes a product database on a fresh host; a missing database is reported and granted on the next converge, a missing account is reported and skipped.
- **D5 Removal is a row state.** `state: absent` runs `DROP OWNED BY` in each named database (it also revokes the database's CONNECT), then drops the login.

## Verification

Static checks of the task file in `databases_readers_test.exs`; the task file was run against `axonn-prod` in check mode (no change over the hand-made role) and against the loop cluster on 217 with the `nobody` account: create, rerun with no change, a write refused, remove, remove again with no change.

## Forward review

### Related changes

None open on the `databases` role.

### Options

Two-way door: one inventory key; an empty list runs nothing.

### Load and time budget

One `getent` and one catalog query per converge, plus one grant task per
reader, database and grant row.

### Complexity

O(readers x databases x grant rows).

### Resource bounds

None new: one login role per reader, no connection held.

### Recursion and re-entry

n/a. A rerun converges to the same grants and reports no change.

### Failure and degraded mode

A missing account or database is skipped with a message; the converge
goes on.

### Security and tenancy

Peer login only, no password; no superuser, create, replication or
BYPASSRLS; every transaction read-only by default; grants only on the
databases a row names. Row-level security of the product still applies.

### Public interface

Inventory keys `lagrange_db_readers`, `lagrange_db_reader_port`,
`lagrange_db_reader_grants`; tag `db_readers`. Additive.

### Observability

Ansible names each reader and database it grants, skips or drops.

### Second and third step

The tenants cluster (port 5433) takes the same rows with
`lagrange_db_reader_port`.
