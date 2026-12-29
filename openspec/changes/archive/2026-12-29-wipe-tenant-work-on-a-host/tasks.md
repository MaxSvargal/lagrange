## 1. Behaviour (`hosting/FR-1960`, `hosting/FR-1961`)

- [x] 1.1 Write `hosting/FR-1960/S1`..`S3` in `packages/lagrange_hosting/test/lagrange/hosting/wipe_test.exs`, then add `Lagrange.Hosting.Wipe`, `mix lagrange.hosting.wipe` and `StoreSnapshots.reap_snapshot/1` (design D1-D4, D6). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH=../../deps mix test test/lagrange/hosting/wipe_test.exs` green.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/wipe.ex -- `sweep/5` removed without `yes` (`if true do`)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/wipe_test.exs -- "a dry run counts every kind and changes nothing"
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/wipe.ex -- dropped the `rescue` in `attempt/1`, so a raising item stops the run
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/wipe_test.exs -- "a failed item is logged with its id and reason and the rest are removed"
- [x] 1.2 Write `hosting/FR-1961/S1` in the same file, then add the optional callback `wipe_tenant_work/1` to `Lagrange.Hosting.Product` (design D5). {tokens: 10000} {tier: deep}
  Verify: the same command green.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/wipe.ex -- `sweep/5` removed without `yes` (`if true do`)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/wipe_test.exs -- "the product's port reports its projects and sites first, under the same yes"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate wipe-tenant-work-on-a-host --strict`, and `mix precommit`. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
