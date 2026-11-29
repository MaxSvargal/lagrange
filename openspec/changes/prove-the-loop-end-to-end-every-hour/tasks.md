## 1. The canary stage timers (`coding-loop/FR-1913`)

- [ ] 1.1 Write `coding-loop/FR-1913/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/health_pass/canary_test.exs` over fixture stage times and a fixture decision log, then `packages/lagrange_loop/lib/lagrange/loop/health_pass/canary.ex` and its call in `findings/1`. Fault-injection plan: count every stage from the start instead of the stage before (caught by S2, coded at 5 + 46 min); report every late stage (caught by S2's one-finding match); let a later stage's time stand for a missing earlier one (caught by S2, landed set with picked missing); alert a finished round before two hours (caught by S3 at 119 min). {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass/canary_test.exs` green (run on 178).

## 2. The host SLOs (`coding-loop/FR-1914`)

- [ ] 2.1 Write `coding-loop/FR-1914/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/health_pass/slo_test.exs` over fixture land outcomes, queue entries, hold and gate times, a fixture decision log and run times, then `packages/lagrange_loop/lib/lagrange/loop/health_pass/slo.ex`, the `--slo` and `--canary` switches of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Fault-injection plan: take landings older than 24 h (caught by S1, a 99999 s lead 25 h old); count failed outcomes (caught by S1); count idle from the hold's start only (caught by S3, 600 s gate); count checkout rows as answers (caught by S4, resher's only ok row is a checkout); count a run with a recent event as stuck (caught by S5). {tokens: 45000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass/slo_test.exs` green (run on 178).

## 3. The role (`deployment/FR-1673`)

- [ ] 3.1 Write `deployment/FR-1673/S1` to `S3` first in `packages/lagrange_host/test/loop_host_hourly_canary_test.exs` over a temporary bare mirror, then `files/lagrange-hourly-canary`, `tasks/hourly_canary.yml`, the two unit templates, the defaults and the health service flags of the loop_host role. Fault-injection plan: seed a mirror that holds a branch (caught by S1's second call); reopen an open round (caught by S2's commit count); drop `--canary` from the service (caught by S3). {tokens: 35000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_hourly_canary_test.exs` green (run on 178; S3 is `local_play`).

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate prove-the-loop-end-to-end-every-hour --strict` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000}
