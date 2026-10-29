## 1. Boundary inside axonn (stage 1)

- [x] 1.1 Confirm `stripe_connect.ex` and `payment_webhook.ex` depend only on `lagrange_payments`. Verify: `git grep "Axonn.Billing" -- apps/axonn/lib/axonn/hosting` is empty. {no-behavior: audit}
  - Decided 2026-10-29: the grep is empty. `stripe_connect.ex` also calls the platform's `Lagrange.Billing.Providers.Stripe.Request` HTTP helper; accepted, since `split-the-platform-package` merges payments into billing.
- [x] 1.2 Create the `lagrange_hosting` package skeleton and define `Lagrange.Hosting.Product` with the five callbacks. axonn implements it and routes its builder calls through it (`register-hosting-as-an-extension` 1.1). Verify: the package compiles; `mix gatehouse.api` lists the behaviour.
  - Decided 2026-10-29: the five "builder calls" were documentation references only; the port's callbacks are `workspace/2` (called by `Publish.Plan`), `preview/2`, `delete_project/2`, `build_env/1` and `completion/2`. Hosting reads the port from the extension's `:product` option through `Lagrange.Hosting.Product.impl/0`.
  - Decided 2026-10-29: the project resource, its Studio lifecycle, the spec, template, schema and outage copy moved too: they name no builder module, and an Ash resource cannot split across packages. Only the `renamed_workers.ex` shims stay in axonn.
- [x] 1.3 `Lagrange.Hosting.Extension` declares hosting's children, queues, crons, routes, `provides: [:app_hosting]` and a boot check that a port module is configured. Verify: tests keyed `platform/FR-034/S3`, `S4`; oracle: started children and the boot message.
  - Decided 2026-10-29: no `routes/0`; hosting's controllers and LiveViews stay in axonn. No `migrations_path/0`; the 21 hosting migrations stay axonn's history.
  - Decided 2026-10-29: the `deployment` queue is used only through `Lagrange.Tenancy.Workers.TenantWorker`, whose queue the registries gate cannot read; it has a classified row in `ops/baselines/registries.baseline` like `tenant_work`.

## 2. Move (stage 2)

- [x] 2.1 Move the generic modules and `Axonn.Routing` into the package as `Lagrange.Hosting.*`, with their tests. Verify: the package suite passes, and the boundary test finds no `Axonn.` reference.
  - Decided 2026-10-29: `Axonn.Routing` becomes `Lagrange.Hosting.Routing`; config moves from `:axonn` to `:lagrange_hosting`; telemetry events move from `[:axonn, ...]` to `[:lagrange, ...]`, which renames the metrics a dashboard reads.
  - Decided 2026-10-29: wire names stay unchanged (`.axonn-app.env`, `AXONN_*` variables, `axonn-slot=` markers, `X-Axonn-Upstream-Failed`), because running applications and hosts read them; they are counted in the package's `old-names.ceiling`.
  - Decided 2026-10-29: the package carries the 31 unit tests that need no axonn file and no hosting table. The rest of axonn's hosting tests (DataCase, Studio-coupled) stay in axonn.
  - Decided 2026-10-29: the public functions only the product calls are named in `usage-rules/api.md`, the package's product-facing API.
  - Decided 2026-10-29: moved code keeps its citations of axonn's spec ids (`agents/`, `sandbox/`, `studio/`, `routing/`), which no Lagrange spec holds; `ops/baselines/cited_ids.tsv` was rewritten to count them. Moved tests keyed by an axonn scenario id are keyed by their subject instead.
- [x] 2.2 Add the expansion migration template that renames stored `oban_jobs.worker` and `effect_runs.resource` names; axonn runs it. Verify: a migration test renames a fixture job row and a fixture effect row, and a second run changes nothing.
  - Decided 2026-10-29: the template also renames `effect_runs.effect`, and its `down` applies the moves in the same order so `Axonn.Routing.` never lands under `Axonn.Hosting.`.

## 3. Contract (stage 3, next release)

- [x] 3.1 Add the contraction migration template, an idempotent rerun that also renames rows written by an old node during the window. Verify: its test passes on a database that has already been renamed.
