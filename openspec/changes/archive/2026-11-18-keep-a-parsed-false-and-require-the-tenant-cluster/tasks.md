## 1. Runtime

- [x] 1.1 Collect values with `value <- [read(row)]`; write "a variable parsed to false sets false, so it overrides a true in config/*.exs" in `packages/lagrange_kernel/test/lagrange/product/runtime_config_test.exs`; oracle: the old `value = read(row)` filter returns `nil` and fails the test.
- [x] 1.2 Group required rows by variable in `missing!/3`; write "required rows that read one variable are satisfied when any of them takes its value" in the same file.

## 2. Hosting rows

- [x] 2.1 Require `hostname`, `socket_dir` and `port` of `:sandbox_database` in `:prod`; give `socket_dir` the former name `<APP>_DB_HOST`; write "production requires the tenant cluster's host and port" and "a host that still holds the former name of a socket directory sets it" in `packages/lagrange_hosting/test/lagrange/hosting/variable_names_test.exs`.
- [x] 2.2 Trim the `AiGateway` keys and `AiToken`'s `gateway_url`; write "model keys and the gateway URL are read without surrounding whitespace" in the same file.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
