## 1. Owners and the repair

- [ ] 1.1 Add `owners: true` to `Gatehouse.OpenSpec.ArchiveReady.reasons/3` by design D1, with a case in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_ready_test.exs` that a missing `Fault-injection:` line is `:agent` and an undecided SCR is `:person`; red today. Verify the file passes and the strings without the option are unchanged. {tokens: 15000}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex -- mark every reason `:agent`: the SCR case fails
  Oracle: matching the reason text for "ticked without" instead of its source passes the case and misses a note of the wrong shape.
- [ ] 1.2 Write `coding-loop/FR-1989/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/finish_archive_repair_test.exs` over the fixture of `finish_arrived_test.exs` with a `ScriptedAgent` coder; S1 is red today, which parks. Then add the repair branch of design D2 to `arrived/3` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and the `:archive_ready` text to `Finish.repair_task/4`. Verify the file and `finish_arrived_test.exs` pass. {after: 1.1} {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- give a repair turn when any reason is `:agent`: S2 fails because a coder is started
  Oracle: a repair turn without a second archive check passes S1's `repair` row and leaves the change unarchived.

## 2. Gates

- [ ] 2.1 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 4000} {tier: standard}
