## 1. Declare

- [ ] 1.1 `export` option on `tenant_content` and its verifier. Verify: test keyed `tenancy/FR-033/S1`; oracle: the compile error names the resource.

## 2. Export

- [ ] 2.1 `Lagrange.Tenancy.Export`, the resumable worker and the manifest. Verify: tests keyed `tenancy/FR-031/S1`-`S4`; oracle: the archive's file list and manifest counts.
- [ ] 2.2 `request_export/2`, the rate limit, the signed link, the mailer and download audit rows. Verify: test keyed `tenancy/FR-031/S5`; oracle: the refusal reason and the audit row.
- [ ] 2.3 `mix lagrange.tenant.export <id>` for operators. Verify: run against a seeded tenant; oracle: the archive in storage.

## 3. Before purge

- [ ] 3.1 `offboard` queues the export; the purge's first pass snoozes on it. Verify: tests keyed `tenancy/FR-032/S1`, `S2`; oracle: no rows removed while the export runs.
- [ ] 3.2 Usage rules and CHANGELOG Unreleased: the button, `export false`. Verify: `mix precommit` passes. {no-behavior: docs}
