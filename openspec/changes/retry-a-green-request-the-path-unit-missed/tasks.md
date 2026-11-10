## 1. Retry timer

- [x] 1.1 Add `lagrange-green.timer.j2`, the schedule default, its enable and link in `prepush.yml` and its retire in `retire.yml`, with `deployment/FR-262/S11` in `packages/lagrange_host/test/loop_host_green_retry_test.exs` first. Verify: the test is red without the timer and green with it. Oracle: the timer is linked into `timers.target.wants`, a second converge changes nothing, and the real service run proves an unacted tip once and then starts no proof.
- [x] 1.2 Document the retry in `docs/agents/gates.md`. {no-behavior: documentation}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
