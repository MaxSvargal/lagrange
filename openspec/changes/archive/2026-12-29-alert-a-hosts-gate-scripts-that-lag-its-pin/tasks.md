## 1. The finding

- [x] 1.1 Write `coding-loop/FR-2134/S1`, `S2` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs` with a fixture Lagrange checkout, a fixture host repository and a stamp file; S1 is red on the base, where no stamp is read. Then read the stamp and the pin in `packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex` and add `host_repo:` and `stamp_lag_hours` to the health settings in `health_pass.ex`. Fault-injection plan: time the lag from the stamp's commit instead of the pin's move (caught by S2); skip the source-record fallback (caught by S4). {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/health_pass_delivery_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex:138 -- time the lag from the stamp's commit; packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex:133 -- leave out the source record
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs:190 -- a pin of 30 minutes ago is a finding; packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs:232 -- no finding without a host repository

## 2. Check hosts

- [x] 2.1 {after: 1.1} Write `coding-loop/FR-2134/S3` first in the same test file with a fake ssh that prints a usage line for one host and fails for the other; it is red until the check hosts are read. Then read each check host's stamp through its usage line as `lagrange-canary` does, and count unread passes per host in the alert's state. Fault-injection plan: alert an unread host on its first pass (caught by S3). {tokens: 40000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/health_pass_delivery_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex:121 -- one unread pass is enough
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs:198 -- the silent host alerts on its first pass

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate alert-a-hosts-gate-scripts-that-lag-its-pin --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
