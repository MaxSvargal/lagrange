## 1. Declare

- [x] 1.1 `export` option on `tenant_content` and its verifier. Verify: test keyed `tenancy/FR-033/S1`; oracle: the compile error names the resource.
  - Decided 2026-10-29: the reason is its own option, `export false` with `export_reason "..."`, since a Spark option takes one value; a blank reason fails like a blank `kept`.

## 2. Export

- [x] 2.1 `Lagrange.Tenancy.Export`, the resumable worker and the manifest. Verify: tests keyed `tenancy/FR-031/S1`-`S4`; oracle: the archive's file list and manifest counts.
  - Decided 2026-10-29: the export lives in Tenancy and reaches storage and members only through new optional `Lagrange.Tenancy.Lifecycle` callbacks (`export_recipients`, `export_objects`, `export_object`, `put_export`, `get_export`, `export_url`, `delete_export`), which Storage and Accounts implement, since Tenancy may name no higher-ranked context.
  - Decided 2026-10-29: the archive and its parts live under `exports/<tenant>/<export>/`, outside the tenant's prefix, so the purge's `delete_prefix` cannot remove an archive the owner has not downloaded; the expiry sweep removes the whole prefix after 7 days.
  - Decided 2026-10-29: each part is stored as `<table>.jsonl` when written and recorded in the run's `done` and `counts`; a retry fetches the stored parts and writes only the rest. The zip is assembled locally from the parts at the end.
  - Decided 2026-10-29: rows are read through `Lagrange.Resource.system_repo/0` per resource in keyset batches of 500, as the purge reads them; kept tables (the purge's `kept`) are not exported.
  - Bug fix 2026-10-29: the keyset sorted and paged by `id`, so a resource without one (`Lagrange.Engine.RunCursor`, keyed by `run_id`) failed the job. Each resource now pages by its primary key, compared column by column; `Lagrange.Platform.TestSupport.TokenCounter` reproduces it in the test keyed `tenancy/FR-031/S1`. No other exported Lagrange resource lacks `id`.
  - Decided 2026-10-29: the stored objects are every key under the tenant's prefix, gathered from the participants; one the store does not hold is logged and listed under `missing_objects`.
  - Decided 2026-10-29: `ExportRun` and `ExportDownload` are kept tenant tables, so they carry the derived row-level security policy; their workers read them without a tenant, which the enforcing change must route through the system repo as it does the purge.
- [x] 2.2 `request_export/2`, the rate limit, the signed link, the mailer and download audit rows. Verify: test keyed `tenancy/FR-031/S5`; oracle: the refusal reason and the audit row.
  - Decided 2026-10-29: the link is `<identity_base_url>/exports/<token>`, a random token whose SHA-256 the run stores; `Export.download/2` checks it, records the download and returns a presigned URL valid 5 minutes. Products route the path.
  - Bug fix 2026-10-29: a product could not call `Export.download/2`: the module is `tier: :internal`, so the layers check rejected `<product> -> Lagrange.Tenancy.Export` though the usage rules named it. `Lagrange.Tenancy.download_export/2` delegates to it, beside `request_export`, and is the one public row (api.snapshot, a `product` row in surface.baseline); the usage rules name it, and the test keyed `tenancy/FR-031/S5` calls it. No other module the usage rules tell a product to call is internal: the remaining non-public names there are config keys (`Lagrange.Tenancy.Export`, `Lagrange.ModelAccess.Backend.DelegatedCli`, `Lagrange.Platform`) and `Lagrange.Resource.Test.Isolation`, which is the platform's own test support.
  - Decided 2026-10-29: memberships carry no roles, so the link goes to every member, captured when the export is queued; with none it goes to `operators_address`, and with neither the failure is logged.
  - Decided 2026-10-29: the rate limit counts owner requests only; an export a purge queued does not hold back the owner's.
- [x] 2.3 `mix lagrange.tenancy.export <id>` for operators. Verify: run against a seeded tenant; oracle: the archive in storage.
  - Decided 2026-10-29: named `lagrange.tenancy.export`, beside its sibling `lagrange.tenancy.purge`, rather than the proposal's `lagrange.tenant.export`; it takes the owner's action and limits. Verified by `test/mix/tasks/lagrange_tenancy_export_test.exs`, which runs the job and reads the archive back from storage.

## 3. Before purge

- [x] 3.1 `offboard` queues the export; the purge's first pass snoozes on it. Verify: tests keyed `tenancy/FR-032/S1`, `S2`; oracle: no rows removed while the export runs.
  - Decided 2026-10-29 (user): there is no grace period between `offboard` and the purge, so `finalize_offboarding` queues the export, in its transaction and before the lifecycle withdraws the members; the export runs on the system repo while the rows remain.
  - Decided 2026-10-29: the purge's first pass snoozes 60 seconds while an export is pending or running, up to `window_seconds` (6 hours by default) from its start; past it the export is failed, alerted and the purge proceeds. The job's last attempt (of 5) records its failure the same way. `before_purge: false` turns the pre-purge export off.
  - Decided 2026-10-29: operators are alerted by a `Logger.error` and the `[:lagrange, :tenancy, :export_failed]` telemetry event.
- [x] 3.2 Usage rules and CHANGELOG Unreleased: the button, `export false`. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: Lagrange has no CHANGELOG yet; the rules went to `packages/lagrange_platform/usage-rules/tenancy.md`.
