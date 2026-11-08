## 1. Wait for a busy seat

- [x] 1.1 Write `deployment/FR-262/S5` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while `lagrange-green` fails on a busy refusal. Then change the start in `files/lagrange-green` by design D1. Oracle: a busy-then-free helper ends in `green` at the sha and no marker; a refusal for another reason writes the marker.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
