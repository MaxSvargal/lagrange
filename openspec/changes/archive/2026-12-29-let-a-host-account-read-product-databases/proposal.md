## Why

The roles that a host's PostgreSQL clusters carry are made in `packages/lagrange_host/priv/ansible/roles/databases/tasks/main.yml:1` and the platform role; none of them lets a person read a product's database.

The owner, 2026-12-08: a teammate (`slavques`) needs read-only access to `axonn_prod` and `axonn_staging` over the SSH account they already have. The role was first made by hand on `axonn-prod`; the owner's rule the same day: "add fixes to Ansible right away, never leave a task on a hack". A hand-made role is lost on rebuild and invisible to the roles.

## What Changes

- The `databases` role gets `db_readers.yml` (`deployment/FR-2233`), run when `lagrange_db_readers` names a row `{account, databases}`: the account's peer login with no attribute and no password, `default_transaction_read_only = on`, and per database CONNECT, USAGE on `public`, SELECT on its tables and sequences and on those the database owner creates later. Nothing that writes.
- A row with `state: absent` drops the reader's grants in each database it names, then its login.
- An account the host lacks or a database that does not exist yet is skipped with a message; the converge goes on.

## Non-Goals

- Making the host account or its SSH key (`add-a-person-to-the-host`).
- Schemas other than `public`, column filtering, and row-level policies.
- Password or TCP logins.

## Impact

- `packages/lagrange_host/priv/ansible/roles/databases` (one task file, defaults, one import) and `packages/lagrange_host/test/databases_readers_test.exs`.

## Consumers

- Axonn: `ops/ansible/inventory/hosts.yml` sets `lagrange_db_readers` on `axonn-prod` for `slavques` on `axonn_prod` and `axonn_staging`; converge with `--tags db_readers`.
  Cost: one login role per reader and its grants; no running process.
  Escape hatch: remove the row's databases, or `state: absent`.
- Reelsberry: none; the default is no reader.
