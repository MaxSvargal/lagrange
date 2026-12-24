## 1. Renew without breaking the ack

- [ ] 1.1 Write `platform/FR-338/S4` in `packages/lagrange_kernel/test/lagrange/platform/job_keeper_test.exs` on the fair engine: a job renewed while it runs is `completed` when it returns. Then write the renewal to `meta.renewed_at` in `Lagrange.Platform.JobKeeper` and have `Lagrange.Tenancy.FairEngine.rescue_jobs/3` leave a job renewed within `rescue_after`. Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/platform/job_keeper_test.exs` passes S1 to S4. {tier: standard}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_job_keeper.ex -- restored the `attempted_at` renewal; S4 fails.
  Caught-by: platform/FR-338/S4
- [ ] 1.2 Say it in `packages/lagrange_kernel/CHANGELOG.md`. Verify: the entry names platform/FR-338. {no-behavior: docs} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
