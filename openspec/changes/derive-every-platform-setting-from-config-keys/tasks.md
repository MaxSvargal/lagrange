## 1. The guard

- [ ] 1.1 Widen `packages/lagrange_kernel/test/lagrange/config_keys_cover_reads_test.exs` to every literal variable name in the runtime packages and `lagrange_payments` (design D5), and write `platform/FR-324/S1` over a fixture file that reads `ACME_SECRET`. Run it on main first and record each failure in this task's commit body; each one gets a row in a later task or a named exception here. Verify the scenario and the kernel's `config_keys_cover_reads_test.exs`. Oracle: S1 passes with the `LAGRANGE_*` filter still in place, which means the fixture is wrong. {tokens: 35000}

## 2. Row options

- [ ] 2.1 Add `default_in:` and `write: false` to `Lagrange.Product.Names` and `Lagrange.Product.Runtime.config/2` (design D3), and write `platform/FR-325/S2` in `packages/lagrange_kernel/test/lagrange/product/runtime_config_test.exs` with the Unisender Go rows of task 3.1. Verify the scenario, `runtime_config_test.exs`, `names_test.exs` and `playbook_variables_test.exs`. Oracle: S2 fails when `write: false` is ignored and the key reaches app env. {tokens: 30000}

## 3. Rows

- [ ] 3.1 Kernel: add the `TELEGRAM_BOT_TOKEN` row and the `UNISENDER_GO_API_KEY` and `UNISENDER_GO_ENDPOINT` rows (`write: false`) to `Lagrange.Platform.Kernel.config_keys/0`. Verify task 1.1's guard no longer names them. Oracle: the guard fails with either row removed. {tokens: 10000}
- [ ] 3.2 Payments: add `LagrangePayments.Extension` with the Stripe, YooKassa and Ameriabank rows, list it under `always:` in `packages/lagrange_payments/mix.exs` (design D2), and write `platform/FR-324/S2` in `packages/lagrange_payments/test/extension_test.exs`. Verify the scenario and the payments suite's provider tests. Oracle: S2 fails when the Ameriabank rows overwrite billing's `ameriabank` options instead of merging. {tokens: 30000}
- [ ] 3.3 Engine: add the `OTEL_EXPORTER_OTLP_ENDPOINT` row and the `:opentelemetry` exporter row to `Lagrange.Engine.Kernel.config_keys/0`, and a `boot_checks/0` warning for a set `OTEL_TRACES_EXPORTER` (design D1, D7), and write `platform/FR-324/S4` and `S5` in `packages/lagrange_engine/test/lagrange/engine/kernel_config_keys_test.exs`. Verify both scenarios, the engine's tracing tests and the guard. Oracle: with only `LAGRANGE_TRACING=0` and an OTLP endpoint set, tracing stays off. {tokens: 20000}
- [ ] 3.4 Hosting: move the gateway socket row onto `LAGRANGE_SANDBOX_MECHANISMS` with the `XDG_RUNTIME_DIR` fallback, make the platform origins row join `PHX_HOST`, and add the `default_in: [prod: ...]` beam, memory, precondition and launch-limit rows (design D1). Write `platform/FR-324/S3` and `platform/FR-325/S1` in `packages/lagrange_hosting/test/lagrange/hosting/config_rows_test.exs`. Verify both scenarios, `sandbox_settings_test.exs` and `variable_names_test.exs`. Oracle: S1 of FR-325 fails when the slice default leaks into `:dev`. {tokens: 40000}

## 4. The finding and the installer

- [ ] 4.1 Add the hand-read match to `Lagrange.Product.Wiring.file_findings/2` (design D4) and write `platform/FR-326/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/product/wiring_test.exs`. Verify both scenarios and the rest of `wiring_test.exs`. Oracle: S2 fails when every `System.get_env` call is reported. {tokens: 30000}
- [ ] 4.2 Make `mix lagrange_payments.install` skip its `System.get_env` lines when the product's `runtime.exs` applies `Lagrange.Product.Runtime.config/2`. Verify the installer test under `packages/lagrange_payments/test/mix/tasks/`. Oracle: the test fails when the reads are still appended. {tokens: 15000}

## 5. Gates

- [ ] 5.1 `mix precommit`, the `lagrange_kernel`, `lagrange_payments`, `lagrange_engine` and `lagrange_hosting` suites and `mix openspec.check` are green, and `mix lagrange.host.playbook` lists the new variables. {no-behavior: gate runs} {tokens: 20000} {tier: standard}

## 6. Products (after the pin)

- [ ] 6.1 Axonn: run `mix lagrange_kernel.upgrade` and read the hand-read findings. Under a production-like environment file, dump the resolved config before and after deleting the reads; the dumps must be equal (design, Risks). In one commit:
  - delete the reads the findings name from `config/runtime.exs`, including `:204-223`, `:560-573`, `:613-616` and `:663-677`;
  - delete `apps/axonn/lib/axonn/environment.ex` and its registration in `apps/axonn/lib/axonn/product.ex`;
  - move Axonn's own variables into rows of one Axonn extension.

  Verify the Axonn suites the touched files map to, `mix lagrange.doctor` under the production-like file, and a dev boot. Oracle: the upgrade prints no hand-read finding. {tokens: 70000}
- [ ] 6.2 Reelsberry: move the `REELSBERRY_*`, `LEGAL_*`, `CROSS_BORDER_REGISTER`, `MEDIA_PROVIDERS` and `RUB_PER_USD` reads into rows of a Reelsberry extension, and delete the `present` helper from `config/runtime.exs`. Verify the Reelsberry suites the touched files map to and a dev boot. Oracle: `config/runtime.exs` holds only the `Product.Runtime` line, and the upgrade prints no hand-read finding. {tokens: 30000}
