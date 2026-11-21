## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn `3c750c545`, pinned to Lagrange `9233b445d`;
- Reelsberry `9cc7d92`.

`platform/FR-228`, in `let-extensions-contribute-routes-and-setup`, added the bind address, the sandbox database rows and the guard for `LAGRANGE_*` reads. Its config tasks are done. Axonn's own change `read-config-and-routes-through-extensions` plans the adoption, and none of its tasks has started.

`Lagrange.Product.Runtime.config/2` writes only rows whose variable is set, so a setting that differs by environment has to live in a product file. `Lagrange.Hosting.SandboxSettings` already shows how one variable's `parse` can read others. Several hosting rows sit on `LAGRANGE_SANDBOX_MECHANISMS` and read the toolchain and bundler variables inside `parse`.

## Goals / Non-Goals

**Goals:**

- A product's `config/runtime.exs` holds the `Product.Runtime` line and the product's own settings, and nothing the platform declares.
- Every platform variable is declared once, in the package that reads it, so the playbook, the doctor and the guard see it.

**Non-Goals:** see proposal.

## Decisions

### D1. New rows, each in the package that reads the setting

| Variable | Package (module) | Row writes | Note |
|---|---|---|---|
| `TELEGRAM_BOT_TOKEN` | kernel (`Lagrange.Platform.Kernel`) | `Lagrange.Accounts.Notification.Telegram, bot_token` | name kept (ecosystem) |
| `UNISENDER_GO_API_KEY`, `UNISENDER_GO_ENDPOINT` | kernel | nothing (`write: false`) | `Credential` reads at call time (`accounts/FR-008`), keeping the key out of app env |
| `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET` | payments (`LagrangePayments.Extension`) | `:lagrange_payments, secret_key / webhook_secret` | `not_in: [:test]` |
| `YOOKASSA_SHOP_ID`, `YOOKASSA_SECRET_KEY`, `YOOKASSA_VAT_CODE` | payments | `:lagrange_payments, :yookassa` | `not_in: [:test]` |
| `AMERIABANK_CLIENT_ID`, `AMERIABANK_USERNAME`, `AMERIABANK_PASSWORD` | payments | `:lagrange_payments, :ameriabank` | merges with billing's `LAGRANGE_AMERIABANK_*` rows |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | engine (`Lagrange.Engine.Kernel`) | `Lagrange.Tracing, enabled` in `:prod` when `LAGRANGE_TRACING` is unset; `:opentelemetry` exporter through `Lagrange.Tracing.Egress` | `LAGRANGE_TRACING`'s row is applied later, so it wins |
| `LAGRANGE_SANDBOX_GATEWAY_SOCKET` | hosting | `parse` falls back to `$XDG_RUNTIME_DIR/ex-sandbox/gateway.sock` and to `nil` when that path is not a socket | the row moves onto `LAGRANGE_SANDBOX_MECHANISMS`, as the toolchain rows did |
| `LAGRANGE_PLATFORM_ORIGINS` | hosting | `parse` joins `PHX_HOST` first, so the set is never empty while the endpoint has a host | removes the product's raise |
| `LAGRANGE_SANDBOX_SLICE` and the beam limits | hosting | `default_in: [prod: ...]`: slice `<app>-sandbox.slice`, `oom_score_adjust: 500`, `memory_high_ratio: 0.85`, `size_vm_to_cpu: true`, `swap_max_mb: 256`; `sandbox_memory_low_mb: 256`; `verify_host_preconditions: true`; launch limit 2 | values copied from `axonn@3c750c545:config/runtime.exs:560-573`; the slice name is the one `lagrange_host`'s confinement role creates |

`OTEL_TRACES_EXPORTER` gets no row. The engine's `boot_checks/0` warns when it is set, because it overrides app config and bypasses `Lagrange.Tracing.Egress`. That is what Axonn's `IO.warn` does today, without the `System.delete_env`.

- **Rejected: renaming the ecosystem names to `LAGRANGE_*`.** Each rename costs a two-deploy window on every host (`deployment/FR-123`), and `deployment/FR-122` exempts these names.
- **Rejected: putting the payment rows in `Lagrange.Billing.Extension`.** A product can take payments without billing (`mix lagrange_payments.install`), and the rows belong to the package that reads them.

### D2. A rows-only payments extension under `always:`

`LagrangePayments.Extension` implements `config_keys/0` alone, and `packages/lagrange_payments/mix.exs` lists it under `always:`. A product with payments installed never registers it and always gets the rows.

- **Rejected: `default:`.** Both products declare a section, so they would have to list it, which is what change `finish-the-extension-surface-for-products` shows they forget.

### D3. `default_in:` and `write: false`

- **`default_in:`** A row with `default_in: [prod: value]` is written in `:prod` with `value` when its variable and former names are unset. A set variable still wins, and other environments are untouched.
  - Rejected: hosting writing these at `boot/0` with `Application.put_env`. That runs after `:ex_sandbox` has read its env and hides the value from `mix lagrange.doctor`.
  - Rejected: `lagrange_host` writing each limit into the env file. That moves tuning constants into every host's inventory.
- **`write: false`.** A row with `write: false` is read by `Lagrange.Product.Names` (the playbook, the doctor, the guard) and skipped by `Product.Runtime.config/2`. It replaces the `parse: &no_config/1` pattern of `Axonn.Environment`.

### D4. The hand-read finding

`Lagrange.Product.Wiring.file_findings/2` gains a match over `config/*.exs`. A call to `System.get_env/1,2`, `System.fetch_env!/1` or `Lagrange.Env.get/1` whose first argument is a literal naming a variable (or a former name) that an installed extension's row declares is reported as `reads VAR, which <Extension>'s row writes to <app> <key>; delete the read`. Only literal names are matched; a computed name is not reported. Like every wiring finding, `mix lagrange_kernel.upgrade` prints it.

- **Rejected: refusing to compile.** A product can still need to override a row for one environment, and the product rule forbids failing an author over a defect the platform tolerates.

### D5. The widened guard

`config_keys_cover_reads_test.exs` checks every literal variable name, not only `LAGRANGE_*`. The scope is the runtime packages, those listing `lagrange_extensions` plus `lagrange_payments`, in `lib` outside `lib/mix/` and outside `quote`. It names the exceptions it allows:

- process and tool names: `PATH`, `HOME`, `USER`, `PORT`, `MIX_ENV`, `MIX_HOME`, `MIX_TEST_PARTITION`, `XDG_*`, `GIT_*`, `PG*`, `PLAYWRIGHT_BROWSERS_PATH`, `CLAUDE_CONFIG_DIR`, `GATEHOUSE_*`;
- the `platform/FR-228` suite switches.

Task 1.1 runs the widened guard on main first and records what it finds, so that the list is measured, not guessed.

### D6. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- The guard runs in the kernel suite.
- The finding runs in `mix lagrange_kernel.upgrade`.
- The playbook agreement test (`deployment/FR-122/S1`) picks up the new rows unchanged.

### D7. An OTLP endpoint alone turns tracing on in production (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). A host that sets `OTEL_EXPORTER_OTLP_ENDPOINT` wants traces, which is what Axonn does today, and `LAGRANGE_TRACING=0` still turns tracing off because its row is applied later (D1). `platform/FR-324/S4` and `S5` pin both halves. Rejected: (b) require `LAGRANGE_TRACING=1` as well. Every host that already sets the endpoint would lose its traces on the pin bump until someone adds a second variable.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Product.Runtime.read/1` (blank as unset, `former:`) | Reused; `default_in:` and `write: false` are two clauses beside it |
| `Lagrange.Product.Names.rows/1` | Reused by the finding and the guard |
| `Lagrange.Hosting.SandboxSettings` (rows on one variable reading others) | The pattern the socket and origins rows follow |
| `config_keys_cover_reads_test.exs` | Widened, not copied |
| `Lagrange.Product.Wiring.file_findings/2` | Extended by one match |
| `Lagrange.Billing.Extension`'s `:ameriabank` rows | Kept; the new secret rows merge into the same keyword |

## Risks / Trade-offs

- [A product relies on a hand read that differs from the row, such as Axonn joining `PHX_HOST`] → The row now does the same. Task 4.1 dumps Axonn's resolved config with and without its hand reads under a production-like environment file, and the two dumps must be equal before the reads go.
- [`default_in: [prod: ...]` starts the beam limits on a product that never set them] → Only products with hosting registered get the rows. The values are the ones the only hosting product runs in production.
- [A secret written into app env by a new row shows in a crash dump] → The Stripe, YooKassa and Ameriabank secrets are in app env today, written by the installer's lines. The Unisender Go key stays out of app env (`write: false`).
- [The widened guard fails on main] → Task 1.1 lists the failures first, and each one gets a row or a named exception in the same task.

## Migration Plan

1. Land the row options, the rows, the payments extension and the finding.
2. Products bump the pin and run `mix lagrange_kernel.upgrade`, which lists each hand read.
3. Each product compares a config dump before and after deleting the reads, then deletes them.
4. Rollback: a product re-adds a read after the `Product.Runtime` line; the later `config` wins.

## Open Questions

None.
