## 1. Switch

- [ ] 1.1 Update `deployment/FR-253/S2` and add `S6` and `S7` in `packages/lagrange_host/test/loop_host_checkouts_test.exs` first, then change `tasks/repo.yml` by D1. Verify: the new tests are red before the change and green after. Oracle: the clone's branch and `HEAD` equal the mirror's after the converge; a kept clone's branch and `HEAD` are unchanged.
  Fault-injection: the switch ignores a modified tracked file, and then S2 finds the branch moved.
  Caught-by: `packages/lagrange_host/test/loop_host_checkouts_test.exs`.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
