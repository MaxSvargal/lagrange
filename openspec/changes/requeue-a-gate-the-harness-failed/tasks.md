# Tasks

Owner order of 2026-12-18 (lane lgfinish-1218); see proposal.md for the evidence.

## 1. Never park a change on a harness verdict

- [ ] 1.1 A finish gate verdict the harness caused is healed, graded once more and, when it stays the harness's, requeued with one `harness:` item and no `finish_parked`; a task gate's harness retry heals the slot first. Verify `coding-loop/FR-10177/S1` and `S2`: `mix test test/lagrange/loop/harness_verdict_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1057 -- guarded the harness clause of finish_change with `false`; the S2 test failed on `assert events(loop, "finish_parked") == []`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_verdict_test.exs:56 -- a finish gate that names no failing step and no finding requeues, never parks
- [ ] 1.2 The watch starts a requeued change after the host backoff and requeues the open finish questions whose reason names no failing step. Verify `coding-loop/FR-10178/S1` and `S2`: `mix test test/lagrange/loop/harness_verdict_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:256 -- dropped the `HarnessVerdict.sweep/1` call from the tick; the S1 test failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_verdict_test.exs:95 -- the watch requeues a finish parked on a harness verdict and starts it after its backoff
- [ ] 1.3 Loop units and the watch's runs write with umask 0002, and a seed is shared with the loop group before a slot is seeded from it. Verify `coding-loop/FR-10179/S1`: `mix test test/lagrange/loop/harness_verdict_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex:391 -- gave the group read only (0o040 for 0o060); the share test failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_verdict_test.exs:150 -- a seed's entries are the loop group's to read and write
