## 1. Behaviour (`gates/FR-1999`)

- [x] 1.1 Write `gates/FR-1999/S1` and `S2` in `packages/gatehouse/test/gatehouse/package_surface/stray_git_test.exs`, then take a `.git` as a repository top only when it is a gitfile or holds `HEAD` (`packages/gatehouse/lib/gatehouse/source_rules.ex`) and walk the consumer roots in the step's process (`packages/gatehouse/lib/gatehouse/package_surface.ex`, `globbed/1`), design D1 and D2. {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/package_surface/stray_git_test.exs,packages/gatehouse/test/gatehouse/run_listing_test.exs` on 2026-12-18: 3 tests, 0 failures.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules.ex:258 -- the base's `File.exists?(Path.join(dir, ".git"))` as the top test
  Caught-by: packages/gatehouse/test/gatehouse/package_surface/stray_git_test.exs:35 -- the memo held 484432 bytes of the stray-`.git` directory's listing against the bound of 100000 (seat 4, 2026-12-18, 1 failure)

## 2. Gates and measurement

- [x] 2.1 {no-behavior: a measurement} Run `precommit-step:package_surface` on a 178 seat before and after, and record MEASURED in design.md and `docs/agents/measurements.md`. {tokens: 8000} {tier: mechanical}
  Verify: the seat's end line `peak P MB` of each run, in design.md, Evidence.
- [ ] 2.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate bound-the-package-surface-steps-memory --strict` and the precommit gate. Verify each exits 0. {tokens: 8000} {tier: gate} {later: docs/agents/later.md a green precommit on a seat; on 2026-12-18 ids, openspec.check (as orchestrator) and validate were clean, and the seat 8 precommit stopped at its 3600 s wall under host load with no red step, peak 2471 MB, anon 1475 MB}
