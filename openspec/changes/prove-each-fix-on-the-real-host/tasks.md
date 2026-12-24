## 1. The probe rule (`verification/FR-1601`)

- [ ] 1.1 Write `verification/FR-1601/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/probe_rule_test.exs` over a fixture openspec tree (changes with set `created:` dates, a git fixture repository with `Change:` commits); S1 and S3 are red on the base, which reads no `Probe:` line. Then add the proposal check, the `{probe}` tick rule in `Gatehouse.OpenSpec.TaskLedger` and the archive reason in `Gatehouse.OpenSpec.ArchiveReady`, and the two lines in the change template. {tokens: 50000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- compare the result date with the change's first commit instead of its newest; S2's early note is accepted and S2 fails.
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex -- skip the probe reason; S3 fails.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/probe_rule_test.exs` green on the 178 lane gate.

## 2. The host keeps probing (`coding-loop/FR-1904`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-1904/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_probe_test.exs` over a fixture checkout with real probe scripts (real processes, no stand-in for the command runner); S1 is red on the base, whose `findings/1` runs no probe. Then add the probe check to `Lagrange.Loop.HealthPass.findings/1` with the limits `probe_days: 30`, `probe_timeout_s: 60`, `probe_period_h: 24`. {after: 1.1} {tokens: 45000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- read the probe's exit from its output instead of its status; S1's script prints a figure and exits 1, so S1 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- drop the once-a-day record; S2's second pass runs the probe again and S2 fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass_probe_test.exs` green on the 178 lane gate.
- [ ] 2.2 After 2.1, add `packages/lagrange_loop/priv/probes/slot-builds.sh` (design D6) and `packages/lagrange_loop/priv/probes/probe-coverage.sh`, each with a test in `health_pass_probe_test.exs` over a fixture slot tree with set mtimes. Oracle: a slot whose package apps are newer than its `jason/ebin` gives a nonzero exit. {after: 2.1} {tokens: 20000}
  Fault-injection plan: packages/lagrange_loop/priv/probes/slot-builds.sh -- compare with the slot directory's mtime instead of the seed copy's; the fixture slot passes and the test fails.
  Verify: the same test file green on the 178 lane gate.

## 3. Gates and the probe

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate prove-each-fix-on-the-real-host --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 2.2} {tokens: 10000} {tier: standard}
- [ ] 3.2 {probe} {no-behavior: a measurement} After landing, run this change's probe on the loops host and write the `Probe-result:` note here. Verify: the note is dated after the newest commit of this change and shows `exit 0`. {after: 3.1} {tokens: 3000} {tier: standard}
