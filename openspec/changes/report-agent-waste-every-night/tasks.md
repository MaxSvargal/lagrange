## 1. The session figures (`coding-loop/FR-1667`)

- [x] 1.1 Write `coding-loop/FR-1667/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/waste_session_test.exs` over a fixture transcript; red on the base, which has no module. Then add `packages/lagrange_loop/lib/lagrange/loop/waste/session.ex`. Fault-injection plan: count a streamed message once per content block (caught by the rounds figure of S1); put the command line in the class key (caught by S2's text check); count a read of a file the session did not write as a poll (caught by S1's polls). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/waste_session_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/waste/session.ex -- a streamed message counted once per line of the transcript
  Caught-by: packages/lagrange_loop/test/lagrange/loop/waste_session_test.exs -- "a message streamed in two lines is one round, and a session with no call has none"
- [ ] 1.2 Write `coding-loop/FR-1667/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/waste_test.exs`: one `waste` event per session with the change and task of its task run, a second pass adds none, and `metrics --waste` prints the 10 most weighted. Then add `packages/lagrange_loop/lib/lagrange/loop/waste.ex` (`scan`, `record`, `rows`, `table`, `run`) and the `--waste`, `--scan`, `--accounts`, `--drafts` switches of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Fault-injection plan: record twice on a rerun (caught by S3); sort by rounds (caught by S4). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/waste_test.exs` green (run on 178).

## 2. The alert and the draft (`coding-loop/FR-1668`, `coding-loop/FR-1669`)

- [x] 2.1 Write `coding-loop/FR-1668/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/waste_alert_test.exs`: the sessions past a bound are one `waste:sessions` in `HealthPass.findings/1` (SCR-001), a session inside its bounds and one older than a day are not. Then add `Waste.findings/1` and call it from `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`. Fault-injection plan: compare with `>=` (caught by S2's session exactly on a bound); read sessions of all time (caught by S2's old session). {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/waste_alert_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/waste.ex -- a figure exactly on its bound counts as passing it
  Caught-by: packages/lagrange_loop/test/lagrange/loop/waste_alert_test.exs -- "a session on a bound, a quiet one and one older than a day give none"
- [x] 2.2 Write `coding-loop/FR-1669/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/waste_draft_test.exs`: a class that grew opens a draft with Evidence, a second week extends it, the same week writes nothing, a class that did not grow or has too few sessions writes nothing. Then add `Waste.grown/2` and `Waste.draft/4`. Fault-injection plan: compare totals instead of per-session means (caught by S1, where the session count doubles and the mean does not grow); draft each run (caught by S2). {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/waste_draft_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/waste.ex -- weekly totals compared instead of means per session
  Caught-by: packages/lagrange_loop/test/lagrange/loop/waste_draft_test.exs -- "more sessions of the same mean is no growth"

## 3. The timer (`deployment/FR-1671`)

- [ ] 3.1 Write `deployment/FR-1671/S1` and `S2` first in `packages/lagrange_host/test/loop_host_waste_test.exs`: the collector grants the steward read of each account's projects directory and names an account it cannot grant, and the role installs the service and the daily timer. Then add `lagrange-waste-access`, the two templates, the task file and the defaults of the loop_host role. Fault-injection plan: grant write (caught by S1's argument check); skip an unreadable account silently (caught by S1's unread file). {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_waste_test.exs` green (run on 178).

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate report-agent-waste-every-night --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
