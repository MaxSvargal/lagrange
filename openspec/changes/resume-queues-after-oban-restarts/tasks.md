## 1. Resume after an Oban restart

- [ ] 1.1 Write `deployment/FR-2219/S1` in `packages/lagrange_kernel/test/lagrange/platform_drain_test.exs`: kill the Oban instance of a resumed drain and insert a job; it is red before the drain watches Oban. Then monitor the Oban instance in `Lagrange.Platform.Drain` and resume its queues after a restart. Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/platform_drain_test.exs` passes. {tier: standard}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_drain.ex -- restored the drain without the Oban monitor; S1 times out waiting for the job.
  Caught-by: deployment/FR-2219/S1

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
