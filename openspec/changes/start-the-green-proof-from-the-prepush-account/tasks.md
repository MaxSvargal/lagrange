## 1. The request and the units

- [x] 1.1 Write `deployment/FR-262/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while the hook calls `lagrange-as`. Then rewrite `templates/post-receive.j2`, add the two unit templates and the tasks in `tasks/prepush.yml` by design D1 to D3. Verify S1 to S3 and the FR-256 and FR-258 scenarios in the same file. Oracle: a push of `main` as another user leaves `lagrange-green-request` holding the sha and starts nothing; an unwritable request leaves a marker; the converge writes and enables the units and a second converge changes nothing.
  - Verified: S1, S2 and S4 are keyed in `packages/lagrange_host/test/loop_host_green_proof_test.exs` (S3 stays in `loop_host_prepush_test.exs`); 4 passed, and `loop_host_prepush_test.exs` 42 passed.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
