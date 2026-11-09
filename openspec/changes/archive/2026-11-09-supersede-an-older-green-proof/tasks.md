## 1. Supersede

- [x] 1.1 Write `deployment/FR-262/S6` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while `lagrange-green` never checks main during its wait. Then change `files/lagrange-green` by design D1 and D2. Oracle: main moving to a descendant during the wait cancels the proof with exit 0 and no marker; main unchanged proves as before; a non-descendant main does not cancel.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
