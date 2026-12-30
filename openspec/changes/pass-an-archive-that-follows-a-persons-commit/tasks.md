## 1. The guard judges each commit

- [ ] 1.1 Write `verification/FR-12277/S1`, `S2` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs`, S1 and S3 red on `main`; then judge each commit of a path in `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex`, with the person's commits of a path from `packages/gatehouse/lib/gatehouse/ceilings.ex`. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/archive_move_test.exs test/gatehouse/open_spec/archive_batch_move_test.exs` is green.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: gate} {tokens: 3000}
