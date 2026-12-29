## 1. Readers in the databases role

- [x] 1.1 Write `deployment/FR-2233/S1`, `S2`, `S3` first in `packages/lagrange_host/test/databases_readers_test.exs`; red with no task file. Then add `db_readers.yml`, `lagrange_db_readers`, `lagrange_db_reader_port` and `lagrange_db_reader_grants` to the `databases` role and import it from `main.yml` under the tag `db_readers`.
  Verify: `cd packages/lagrange_host && mix test test/databases_readers_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/databases/tasks/db_readers.yml -- dropped NOBYPASSRLS from the login and replaced DROP OWNED BY with REVOKE ALL FROM; deployment/FR-2233/S1 and S2 went red, green again once restored.
  Caught-by: packages/lagrange_host/test/databases_readers_test.exs -- deployment/FR-2233/S1 and S2

## 2. The host task

- [x] 2.1 {needs: host axonn-prod} Apply the host steps below; this change applies none of them. {no-behavior: host steps} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

  Steps, in order:
  1. Bump the Lagrange pin of Axonn to this change's commit with the `slavques` row in `ops/ansible/inventory/hosts.yml`.
  2. `mix host.converge --host axonn-prod --tags db_readers --check` shows no change (the role was made by hand on 2026-12-08 with the same grants), then converge without `--check`.
