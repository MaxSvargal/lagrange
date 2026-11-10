## 1. Write in place

- [x] 1.1 Change `post-receive.j2` and `lagrange-green-full.service.j2` to write in place, and update `deployment/FR-262/S1` and `S2` in `packages/lagrange_host/test/loop_host_green_proof_test.exs` first. Verify: the test is red against the `mv` hook and green after. Oracle: the request keeps its inode across two pushes, and an unwritable request is recorded.
- [x] 1.2 Document the whole-proof request and the marker in `docs/agents/gates.md`. {no-behavior: documentation}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
