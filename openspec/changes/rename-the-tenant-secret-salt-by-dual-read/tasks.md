## 1. The label

- [ ] 1.1 Write `sandbox/FR-1577/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/secret_label_test.exs`; red today. Then add `secret_label` to `packages/lagrange_hosting/lib/lagrange/hosting/sandbox_credential.ex` with a migration under `packages/lagrange_hosting/priv` that backfills the old label (design D1), and derive with the recorded label in `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex`. Verify the file and `credentials_test.exs` pass. {tokens: 30000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex -- derive with the new label for every row: S1 fails on the key of a backfilled row
  Oracle: the old fixed label passes S1 and fails S2.

## 2. Baseline and gates

- [ ] 2.1 Narrow the `ops/baselines/old_names.tsv` row for the label to the migration and the legacy attribute. Verify `mix precommit` reports no `old_names` finding. {after: 1.1} {no-behavior: baseline data} {tokens: 5000}
- [ ] 2.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
