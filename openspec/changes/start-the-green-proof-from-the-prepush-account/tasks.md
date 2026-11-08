## 1. The request and the units

- [ ] 1.1 Write `deployment/FR-262/S1` to `S3` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red while the hook calls `lagrange-as`. Then rewrite `templates/post-receive.j2`, add the two unit templates and the tasks in `tasks/prepush.yml` by design D1 to D3. Verify S1 to S3 and the FR-256 and FR-258 scenarios in the same file. Oracle: a push of `main` as another user leaves `lagrange-green-request` holding the sha and starts nothing; an unwritable request leaves a marker; the converge writes and enables the units and a second converge changes nothing.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
