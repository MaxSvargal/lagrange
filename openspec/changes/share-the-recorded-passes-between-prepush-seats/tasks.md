## 1. Share the store

- [ ] 1.1 Write `deployment/FR-263/S1` to `S3` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while seat clones keep real directories. Then add the directory task, `PREPUSH_PASSES` and the linking in `lagrange-prepush` by design D1 and D2. Oracle: two seats link to the same directory, a pass recorded through one shows in the other, an existing real store is merged.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
