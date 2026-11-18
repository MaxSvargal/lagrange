## Why

`Lagrange.Product.Runtime.config/2` (`platform/FR-087`) collected values with
`for row <- rows, value = read(row), value != nil`. Inside `for`, `value = read(row)`
is a filter, so a row whose parse returns `false` was dropped. Every off switch read
this way (`LAGRANGE_CADDY_RECONCILER`, the reap, idle-stop and compaction switches)
could not turn off what `config/*.exs` turns on: Axonn's `config/prod.exs` enables the
Caddy reconciler and `LAGRANGE_CADDY_RECONCILER=0` left it on. Axonn reads that
variable by hand in `runtime.exs` until its pin carries this fix.

The tenant cluster's `LAGRANGE_TENANT_DB_HOST` and `LAGRANGE_TENANT_DB_PORT` are read
by every sandbox database operation, yet production booted without them and failed
later at the first provision. The host variable feeds two rows (`hostname` for a
name, `socket_dir` for an absolute path), so `required_in` on either alone would
fail a valid host the other row takes.

`LAGRANGE_AI_*` values written with a trailing newline reached the gateway as is.

## What Changes

- `Runtime.config/2` keeps a parsed `false` (`value <- [read(row)]`).
- `Runtime.config/2` counts a required variable as present when any row that reads
  it takes a value, and names each missing variable once.
- `:sandbox_database`'s `hostname`, `socket_dir` and `port` rows are required in
  `:prod`; `socket_dir` lists the former name `<APP>_DB_HOST`, as `hostname` does.
- The `AiGateway` keys and `AiToken`'s `gateway_url` are trimmed.

## Non-Goals

- New requirements: `platform/FR-087` already says the call reads every setting and
  fails a production boot naming a missing required variable; the tests are subjects
  under its S1 and S2.
- A general "one of these variables" rule across different variables.

## Impact

- `lagrange_kernel`: `Lagrange.Product.Runtime` and `runtime_config_test.exs`.
- `lagrange_hosting`: `Lagrange.Hosting.Extension` and `variable_names_test.exs`.
- Products: a production environment without `LAGRANGE_TENANT_DB_HOST` or
  `LAGRANGE_TENANT_DB_PORT` now fails at boot naming them. A switch set to a false
  value now overrides `config/*.exs`.
