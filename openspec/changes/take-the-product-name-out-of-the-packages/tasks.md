Run `mix gatehouse.brief` for a package before its group, and that package's test command while iterating. The kit's events, headers and serving path are `drop-the-axonn-defaults-from-the-shell` groups 2 and 3, not this change.

## 1. The gate

- [x] 1.1 Add the `old_names_package_rows` rule to `ops/lib/gates/source_rules/old_names.ex`, and give each kept package row in `ops/baselines/old_names.tsv` its kind's prefix. Verify: `testing/FR-1359/S1` and `S2` pass in `ops/test/gates/old_names_test.exs`. {tokens: 60000}
  Fault-injection: ops/lib/gates/source_rules/old_names.ex -- the rule reads the whole reason with `=~` rather than its prefix, so `test fixture: persisted: x` passes.
  Caught-by: ops/test/gates/old_names_test.exs -- `testing/FR-1359/S1`.

## 2. Internal names

- [x] 2.1 Rename `:axonn_parent`, the `:axonn_run_transcript` table, the step-cost handler id, the dev workspace fake's author and directory, the `axonn_backend` field and the kernel's test addresses to `lagrange` names, and delete their rows. Verify: the `lagrange_resource`, `lagrange_engine`, `lagrange_observability`, `lagrange_model_access` and `lagrange_kernel` tests that touch them pass, and `source_rules` is green. {no-behavior: internal keys no reader outside the package sees} {tokens: 60000}

## 3. Wire names

- [x] 3.1 Write `lagrange_owner` in `fair_engine.ex` and read both keys in `LagrangeTestKit.Owner`. Verify: `platform/FR-274/S1`. {tokens: 40000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex -- the reader drops `axonn_owner`.
  Caught-by: packages/lagrange_kernel/test/lagrange/tenancy/owner_meta_test.exs -- `platform/FR-274/S1`.
- [x] 3.2 Broadcast on `lagrange:drain` and subscribe to both topics. Verify: `platform/FR-274/S2`. {tokens: 40000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_drain.ex -- the drain subscribes only to `lagrange:drain`.
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_drain_topic_test.exs -- `platform/FR-274/S2`.
- [x] 3.3 Rename `x-axonn-refused` in the egress proxy and the template recorder, and `X-Axonn-Upstream-Failed` in the edge route and the cold-start reader, which reads both. Verify: `platform/FR-274/S4` and `S5`. {tokens: 50000}
  Fault-injection: packages/lagrange_browser/priv/template-recorder/capture.mjs -- `capture.mjs` keeps reading `x-axonn-refused`.
  Caught-by: packages/lagrange_browser/test/egress_proxy_test.exs -- `platform/FR-274/S4`.

## 4. Product-configured names

- [x] 4.1 Read the canvas fold's attribute prefix from `config :lagrange_canvas, :attribute_prefix`, `data-lagrange` by default. Verify: `platform/FR-274/S3`, and the fold tests pass with Axonn's prefix configured. {tokens: 50000}
  Fault-injection: packages/lagrange_canvas/lib/lagrange_canvas/fold/scanner.ex -- `scanner.ex` keeps `data-axonn-element` as a literal.
  Caught-by: packages/lagrange_canvas/test/fold_prefix_test.exs -- `platform/FR-274/S3`.
- [x] 4.2 Read the literal account names of `account_name_literal` from `shell: [account_names: ...]`, set Lagrange's in `.gatehouse.exs`, and word the message without a product variable. Verify: `packages/gatehouse/test/gatehouse/source_rules/shell_test.exs` passes with neutral names. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/shell.ex -- an unset list falls back to `axonn`.
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/shell_test.exs -- its tests.

## 5. Fixtures

- [x] 5.1 Give every test file under `packages/` with a `test fixture: a neutral name when the file is next touched` row a neutral name (the `ops/test` rows stay for a later change), and delete the rows. Verify: each touched package's suite passes and `old_names_rows` reports no dead row. {tokens: 150000}
  {no-behavior: test data only}

## 6. Close

- [x] 6.1 Add the CHANGELOG entries for the renamed wire names, the canvas key and the gatehouse key. Verify: `mix precommit`, then `mix prepush` once on the head, and `git grep -n -i axonn -- packages ':!*/CHANGELOG.md'` lists only rows of the kept kinds. {tokens: 25000}
  {no-behavior: changelog}
- [x] 6.2 In Axonn, bump the pin with `mix lagrange.upgrade`, set `attribute_prefix: "data-axonn"` and its account names, and run its precommit. Verify: Axonn's `mix precommit` and its canvas and edge-fallback tests pass. {tokens: 60000}
  {no-behavior: consumer pin bump}

## 7. Window end

- [x] 7.1 After 2026-12-31, drop the old reads of `axonn_owner`, `axonn:drain` and `X-Axonn-Upstream-Failed` and their window rows. Verify: `old_names_window` is green and the owner and drain tests read only the new names. {tokens: 30000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex -- a queued job is adopted under a second owner key.
  Caught-by: packages/lagrange_kernel/test/lagrange/tenancy/owner_meta_test.exs -- its tests.
