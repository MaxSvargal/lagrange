## 1. Supersede

- [ ] 1.1 Write `deployment/FR-262/S6` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while `lagrange-green` waits behind an older proof. Then change `files/lagrange-green` by design D1 and D2. Oracle: an older running main proof is cancelled when a descendant starts and writes no marker; a non-ancestor and a proof without a record are left alone.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
