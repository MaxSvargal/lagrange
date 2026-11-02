## 1. The lock

- [x] 1.1 Add `Gatehouse.HeavyRun` with `hold/2` and `turn/2`, and `mix gatehouse.heavy`. Verify: tests keyed `testing/FR-935/S1` to `S5` in `packages/gatehouse/test/gatehouse/heavy_run_test.exs`, each holder and waiter a real OS process running a fake heavy command, one killed with `SIGKILL`.
- [x] 1.2 Take it in `mix prepush` and `mix test.lanes` over the whole tree. Verify: tests keyed `testing/FR-935/S6`, with fake lanes and a fake gate.
- [x] 1.3 Take a turn in `Molecule.run/4`, the image-building tests and the browser container tests, and delete `LagrangeHost.DockerDisk`. Verify: tests keyed `testing/FR-935/S7` with a fake `docker`; `git grep DockerDisk` names only this change and archives.

## 2. The Docker tier

- [x] 2.1 Exclude `:integration_docker` in `lagrange_host`, `ops` and `lagrange_browser`'s helpers and give the tier its gate lanes. Verify: tests keyed `testing/FR-936/S1` to `S3`; `mix test.affected --dry-run` and `mix test.tiers --dry-run` print the lanes and start nothing.

## 3. The fix

- [x] 3.1 `mix gatehouse.fix` raises when a fix fails. Verify: tests keyed `verification/FR-911/S1` and `S2`.

## 4. The policy

- [ ] 4.1 State the order of runs in `docs/agents/testing-runs.md`, and the lock and `mix gatehouse.heavy` in `docs/agents/gates.md` and the host-build rehearsal line. Verify: `mix docs.rules` exits 0.
