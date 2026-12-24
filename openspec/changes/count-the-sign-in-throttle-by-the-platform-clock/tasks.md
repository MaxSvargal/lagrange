## 1. The clock

- [ ] 1.1 Write `accounts/FR-095/S1` to `S3` first in `packages/lagrange_web_kit/test/lagrange_web/auth/throttle_clock_test.exs` with `LagrangeTestKit.Clock.freeze/1` and `advance/1`; red today. Then add `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle/clock_window.ex` (design D1, D2), pass it as `Throttle.Counter`'s `:algorithm`, and read `Lagrange.Engine.Clock` in `over/3` of `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex`. Verify the file and `throttle_test.exs` pass, and the new file under `--repeat-until-failure 20`. {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex -- `over/3` keeps `System.system_time/1`: S1 fails on the stated wait
  Oracle: the `accounts/FR-049` scenarios pass unchanged.

## 2. Gates

- [ ] 2.1 Update `packages/lagrange_web_kit/api.snapshot` for the new module, run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
