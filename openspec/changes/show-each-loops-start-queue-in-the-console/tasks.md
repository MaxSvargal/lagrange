## 1. The reporter sends the queue

- [ ] 1.1 Write `coding-loop/FR-838/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/queue_report_test.exs`, building the reporter's rows from a temp repository with approved changes, a claim, an `all` hold and an unprioritized hold; red on the base, where no `loop.queue` subject exists. Then expose the watch's decision for the reporter (design D1) and add the `loop.queue/REPO` subject, the 50-entry cap and the base commit (D2, Risks) to `Lagrange.Loop.StateReporter`. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/queue_report_test.exs test/lagrange/loop/state_reporter_test.exs --max-cases 2` green; S1 to S3 red on the base.
  Fault-injection plan: sort the entries by change id in the reporter instead of using the decision's order; S1 must fail on the rank of `b`. Drop the priority-hold lookup; S2 must fail with `q` not marked. Drop the inherited flag; S3 must fail.

- [ ] 1.2 After 1.1, write `coding-loop/FR-839/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/queue_cause_test.exs`; red on the base. Then add the `nothing_startable` cause chosen in the order of design D4 to the subject. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/queue_cause_test.exs --max-cases 2` green.
  Fault-injection plan: report `every-change-waiting` before `all-hold`; S1 must fail on the cause. Emit the field when one entry is startable; the first test of S1 must fail on its absence check.

## 2. The console shows it

- [ ] 2.1 After 1.1, write `monitoring-console/FR-033/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/queue_test.exs`, ingesting a `loop.queue/lagrange` subject whose order differs from a name sort and from the forecast; red on the base. Then read the subject in `LagrangeConsole.Work`, show it on the Overview loop card and the Changes page in the reported order, with labels in both language catalogues. {tokens: 70000} {tier: standard}
  Verify: `cd apps/lagrange_console && MIX_ENV=test nice -n 10 mix test test/lagrange_console_web/queue_test.exs test/lagrange_console_web/overview_test.exs test/lagrange_console_web/changes_test.exs --max-cases 2` green.
  Fault-injection plan: sort the entries by rank through the forecast order or by name; S1 must fail on the order. Drop the hold's `by` from the row; S1 must fail on `person`.

- [ ] 2.2 After 2.1, write `monitoring-console/FR-034/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/queue_test.exs`, in English and in Russian; red on the base. Then add `nothing startable because` with the cause and the `queue not reported` text, with their catalogue entries. {tokens: 40000} {tier: standard}
  Verify: `cd apps/lagrange_console && MIX_ENV=test nice -n 10 mix test test/lagrange_console_web/queue_test.exs --max-cases 2` green.
  Fault-injection plan: render an empty list for a loop with no subject; S2 must fail. Drop the cause detail; S1 must fail on the hold text.

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate show-each-loops-start-queue-in-the-console --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
