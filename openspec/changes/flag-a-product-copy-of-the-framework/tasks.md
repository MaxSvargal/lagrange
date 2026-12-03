## 1. Measure

- [ ] 1.1 Compute design D2's share for every Axonn file under the default roots against Lagrange's shipped files, and record the distribution and the chosen default in `design.md`. Verify the table lists the five evidence rows. Oracle: `ops/lib/tier_lanes.ex` scores above the chosen share. {no-behavior: measurement}

## 2. Copy gate

- [ ] 2.1 Write `testing/FR-1204/S1` and `S2` in `packages/gatehouse/test/gatehouse/framework_copies_test.exs`, and `testing/FR-927/S1` and `S2` in `packages/gatehouse/test/gatehouse/product_ops_test.exs` (the test `keep-one-copy-of-the-tooling`'s contract names), over a fixture product and dependency; add `Gatehouse.FrameworkCopies` and its step to the preset's precommit. Verify the four scenarios and `preset_test.exs`. Oracle: S2 passes when the content matcher compares file names instead of lines.

## 3. Inventory defaults

- [ ] 3.1 Write `deployment/FR-316/S1` and `S2` in `packages/lagrange_host/test/inventory_defaults_test.exs`; extend `LagrangeHost.Inventory`, add the task `mix host.inventory_defaults [--fix]` in `packages/lagrange_host/lib/mix/tasks/host.inventory_defaults.ex` with a line-level remover that keeps comments, and add the preset step `inventory_defaults` whose fix runs it. Verify both and the `lagrange_host` suite. Oracle: S1 passes when `mix host.inventory_defaults --fix` drops a key whose value differs from the default.

## 4. Products (after the pin)

- [ ] 4.1 Axonn: run `mix host.inventory_defaults` and `mix host.inventory_defaults --fix`, review the removed keys, and add `allow:` entries naming the pending change for each copy still present. Verify `mix precommit` and `mix host.inventory_defaults`. Oracle: `ansible-inventory --list` output is identical before and after `mix host.inventory_defaults --fix`.
- [ ] 4.2 Reelsberry: the same. Verify `mix precommit` and `mix host.inventory_defaults`.

## 5. Gates

- [ ] 5.1 `mix precommit`, the gatehouse and `lagrange_host` suites and `mix openspec.check` are green. {no-behavior: gate runs}
