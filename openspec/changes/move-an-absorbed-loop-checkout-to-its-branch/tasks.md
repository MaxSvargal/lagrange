## 1. Absorbed checkout

- [x] 1.1 Add `deployment/FR-253/S8` in `packages/lagrange_host/test/loop_host_checkouts_test.exs` first, then change `tasks/repo.yml`. Verify: the new test is red before the change and green after, and the diverged-branch test of `deployment/FR-253/S2` stays green. Oracle: the clone's `HEAD` equals the mirror's branch after the converge, the setup ran once, and a clone with a local commit the mirror lacks is unchanged.
  Fault-injection: the classifier ignores the `git cherry` result, and then the kept-and-named test finds the clone moved.
  Caught-by: `packages/lagrange_host/test/loop_host_checkouts_test.exs`.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
