## 1. The canary stage timers (`coding-loop/FR-1913`)

- [x] 1.1 Write `coding-loop/FR-1913/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/health_pass/canary_test.exs` over fixture stage times and a fixture decision log, then `packages/lagrange_loop/lib/lagrange/loop/health_pass/canary.ex` and its call in `findings/1`. Fault-injection plan: count every stage from the start instead of the stage before (caught by S2, coded at 5 + 46 min); report every late stage (caught by S2's one-finding match); let a later stage's time stand for a missing earlier one (caught by S2, landed set with picked missing); alert a finished round before two hours (caught by S3 at 119 min). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass/canary_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/canary.ex -- every stage is counted from the round's start instead of from the stage before it
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/canary_test.exs -- "a stage still inside its bound is no finding yet"
- [x] 1.2 Write the faults of 2026-12-02 as `coding-loop/FR-1913/S2` cases first in `packages/lagrange_loop/test/lagrange/loop/health_pass/canary_test.exs` over fixture task runs and events read through `Canary.stage_times/5`, then that pure function in `packages/lagrange_loop/lib/lagrange/loop/health_pass/canary.ex`. Each fault gives one alert naming its stage under an hour after its onset: a deps cache that does not match its lock or is a link (red remote gates with `lock mismatch`, `canary:gated`), a stale usage-limit hold while the account answers (no turn, `canary:coded`), a landing check refused under the check host's idle-core floor (no `train_landed`, `canary:landed`), a shared build recompiled under the running loop VM (no task run, `canary:picked`). Fault-injection plan: count a red or a `local` gate as gated (caught by the lock mismatch and fall-back cases); take the first event in read order rather than in time (caught by the record-before-its-stage case); count a task run before the start (same case). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass/canary_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/canary.ex -- any green gate run counts as gated, a `local` one too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/canary_test.exs -- "a check that fell back to this host is no gate on the check host"

## 2. The host SLOs (`coding-loop/FR-1914`)

- [x] 2.1 Write `coding-loop/FR-1914/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/health_pass/slo_test.exs` over fixture land outcomes, queue entries, hold and gate times, a fixture decision log and run times, then `packages/lagrange_loop/lib/lagrange/loop/health_pass/slo.ex`, the `--slo` and `--canary` switches of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Fault-injection plan: take landings older than 24 h (caught by S1, a 99999 s lead 25 h old); count failed outcomes (caught by S1); count idle from the hold's start only (caught by S3, 600 s gate); count checkout rows as answers (caught by S4, resher's only ok row is a checkout); count a run with a recent event as stuck (caught by S5). {tokens: 45000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass/slo_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/slo.ex -- landings older than 24 h are counted in the green-to-landed lead
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/slo_test.exs -- "green to landed is the longest lead of the last 24 h"

## 3. The role (`deployment/FR-1673`)

- [x] 3.1 Write `deployment/FR-1673/S1` to `S3` first in `packages/lagrange_host/test/loop_host_hourly_canary_test.exs` over a temporary bare mirror, then `files/lagrange-hourly-canary`, `tasks/hourly_canary.yml`, the two unit templates, the defaults and the health service flags of the loop_host role. Fault-injection plan: seed a mirror that holds a branch (caught by S1's second call); reopen an open round (caught by S2's commit count); drop `--canary` from the service (caught by S3). {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_hourly_canary_test.exs` green (run on 178; S3 is `local_play`).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-hourly-canary -- `start` reopens the task while a round is still open
  Caught-by: packages/lagrange_host/test/loop_host_hourly_canary_test.exs -- "start reopens the task once and leaves an open round alone"

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate prove-the-loop-end-to-end-every-hour --strict` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
