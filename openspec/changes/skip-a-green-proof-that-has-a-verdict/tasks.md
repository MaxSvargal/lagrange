## 1. Skip a sha with a verdict

- [x] 1.1 Write `deployment/FR-262/S7` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while a second run re-proves a failed sha. Then add the marker check in `files/lagrange-green` by design D1. Oracle: a marker naming the sha or a green at or past it starts no proof and leaves the marker; a newer sha is proved.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
