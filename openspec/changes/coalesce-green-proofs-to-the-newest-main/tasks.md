## 1. Coalesce

- [ ] 1.1 Rewrite `deployment/FR-262/S6` and write `S8` and `S9` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while `lagrange-green` cancels on a newer main. Then change `files/lagrange-green` by design D1 and D2 and delete the poll. Oracle: main moving during a proof never cancels it and green reaches that sha; after it ends the newest main is proved and intermediates are not; pushes every few seconds against a slow proof still move green each proof.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
