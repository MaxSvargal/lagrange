## 1. One landing check and the base-red rule (`coding-loop/FR-10391`, `coding-loop/FR-10392`, `coding-loop/FR-10396`)

- [x] 1.1 In the `ops` app, scan the writers of main and green (`ops/test/landing_writers_test.exs`); add `Gatehouse.Landing` (`findings/2`, `refusing/2`, `checks/2`), call it from `Lagrange.Loop.Land`, `Gatehouse.OpenSpec.Land.Steps.landing/2` (before the queue's finish gate) and `Gatehouse.HotfixLand`; the train pushes `main` only; `Gatehouse.Reds.record/2` writes a row per named file; `mix lagrange.upgrade`'s `main_red` uses `refusing/2`. {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/landing_test.exs,packages/lagrange_loop/test/lagrange/loop/land_base_red_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/land_route_test.exs,ops/test/landing_writers_test.exs --wait 1800` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- `static/3` back to `Gatehouse.StaticCheck.run/1` with a `file: nil` finding.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_base_red_test.exs -- `coding-loop/FR-10392/S1` and `S3`.

## 2. Follow, the failed entry, the lock and idempotence (`coding-loop/FR-10393` to `coding-loop/FR-10395`)

- [x] 2.1 `Land.follow/3` moves only forward and leases the push on `origin`'s value; the lander skips a failed head and goes on; `Train.superseded/5` logs and opens an item and keeps a dirty lane; `Lock.take/1` removes a stale lock under a takeover guard; `drop_merged` reads the branch ref too. {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/land_base_red_test.exs,packages/gatehouse_openspec/test/gatehouse/open_spec/land_route_test.exs,packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs --wait 1800` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/lock.ex -- `grab/2` back to `File.rm/1` of the lock.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_route_test.exs -- `coding-loop/FR-10395/S1`.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs} `openspec validate land-every-route-through-one-check --strict` and `mix gatehouse.openspec.check`. {tokens: 3000} {tier: gate}
