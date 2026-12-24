## 1. Land a host-proven train

- [x] 1.1 Write `coding-loop/FR-649/S1` to `S5` first in `ops/test/land_host_test.exs` with local bare remotes and a stubbed host command (the wait output and the host ledger); S1 is red on the base, where `mix lagrange.land` has no `--prepush`. Then add `:land` to `Gatehouse.Config`, make the records path, patch fetch and ssh reader of `Gatehouse.Handback.Host` public, and add `Ops.Land.Host` and the `--prepush`/`--train` switches (design D1 to D4). Verify S1 to S5 and `ops/test/land_batch_test.exs`. Oracle: a push without leases or to every remote fails S4 or S5; importing in the caller's checkout changes its HEAD in S1; skipping the ancestry test pushes the server again in S3.
  Fault-injection: ops/lib/land_host.ex -- pushing to every `git remote` instead of the declared refs; the ancestry test against the handback remote's `main` removed; the import in the caller's checkout (`git checkout --detach`) instead of a throwaway worktree
  Caught-by: ops/test/land_host_test.exs:236 -- "an undeclared remote gets nothing"; :187 -- "a rerun pushes only the lagging remote, and a third reports already landed"; :111 -- "a green train lands on the declared refs, its pass in the caller's ledger"
- [ ] 1.2 After 1.1, set `land: [publish: [{"server", ["main", "green"]}, {"origin", ["main"]}], cadence_hours: 6]` in `.gatehouse.exs` and name `mix lagrange.land --prepush SHORT --push` in the landing paragraph of `docs/agents/gates.md`. Verify `mix gatehouse.openspec.check` passes and `Gatehouse.Config.load/1` reads the `land:` key of the file (a test in `ops/test/land_host_test.exs`). {no-behavior: configuration and text}

## 2. Cadence

- [x] 2.1 Write `coding-loop/FR-650/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_overdue_test.exs` with a queue file and a fixed clock; S1 is red on the base, where `status` prints no `overdue:` line. Then add `Gatehouse.OpenSpec.Land.overdue/3` and the status line (design D5). Verify S1, S2 and `land_queue_test.exs`. Oracle: comparing against the newest entry instead of the oldest passes S2 and fails S1.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- `overdue/3` reading the newest entry (`Enum.max_by` for `Enum.min_by`) instead of the oldest; the `cadence_hours` threshold dropped (any wait is overdue)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_overdue_test.exs:54 -- "the oldest entry decides, and no cadence_hours is never overdue"; :46 -- "a fresh queue is not overdue"
- [ ] 2.2 After `land-green-lanes-in-host-trains` lands, write `coding-loop/FR-650/S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_cadence_test.exs`, then let the watch start the lander for an overdue queue nothing holds and open one inbox item for one held past `cadence_hours`. Verify S3. Oracle: starting on any non-empty queue starts a second lander while one lives.

## 3. Host proof

- [ ] 3.1 {needs: host dev1} After 1.2, land one real train with `mix lagrange.land --prepush SHORT --push` and once more with the same id; record the wall time of both runs as `MEASURED <date>` in `docs/agents/measurements.md` and the second run's `already landed`. {no-behavior: measurement}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate land-a-host-proven-train-in-one-command --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
