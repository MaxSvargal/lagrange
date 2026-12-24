## 1. One list of served products

- [ ] 1.1 Write `deployment/FR-366/S1`, `S2` and `S3` first in `packages/lagrange_host/test/backups_guest_coverage_test.exs`, rendering `product-product-dumps.j2`, `product-files-snapshot.j2`, `product-files-prune.j2` and `product-objects-prune.j2` through `priv/bin/render.sh` with a host that lists `shop` as a guest; S1 and S2 are red while the templates read `lagrange_host_products` alone, and S3 compares each file with the bytes rendered from the base commit. Then add `lagrange_backup_served` to `roles/backups/defaults/main.yml` and make the four lists read it (D1, D2). Verify the three scenarios and `test/backups_scenario_render_test.exs`. Oracle: a list that adds the guests to the dump loop only leaves S1's `--tag shop` assertion red; a snapshot template that writes an extra loop line on a host with no guest changes the bytes and fails S3. {tokens: 60000} {tier: standard}

## 2. The drill grades coverage

- [ ] 2.1 Write `deployment/FR-366/S4`, `S5` and `S6` first in `packages/lagrange_host/test/backups_guest_coverage_molecule_test.exs` under `:integration_docker`, over the `backups` scenario with `shop` added as a guest row, a tenant file, an asset and a row in `shop_prod` made in `prepare.yml`; all three are red while the drill knows no guest. Then add the `coverage` step to `product-restore-drill.j2` and its `last.json` entries (D3). Verify the three scenarios and the scenario's existing drill checks. Oracle: a coverage step that checks `lagrange_host_products` alone records no `shop` and fails S4; a step that treats a missing root as a failure fails S6; a step with no age test on the dump passes S5's stale dump and fails S5. {tokens: 90000}
- [ ] 2.2 Extend `<host>-restore files` so a restore of a served guest's snapshot is by `--product <name>` and the in-place restore without a flag restores each served name (D2); add a restore line to `deployment/FR-366/S4` in the same Molecule test. Verify S4 and `test/restore_guard_test.exs`. Oracle: a restore that takes plain `latest` brings back one product's tree and fails the line. {tokens: 40000} {tier: standard}

## 3. Converge shows the gap

- [ ] 3.1 Write a test in `packages/lagrange_host/test/host_inventory_test.exs` first for the summary line, calling it as `Mix.Tasks.Host.Converge` does with a stub `ansible-playbook`; red while no summary exists. Then add the summary to `LagrangeHost.Inventory` and print it before Ansible starts (D4). Verify it, and that a guest with no root still lets the converge run. Oracle: a summary printed after `LagrangeHost.converge/3` fails the stub's not-yet-called assertion. {tokens: 30000}

## 4. Docs

- [ ] 4.1 Document the served-product rule, the `assets_bucket` row key and the drill's `coverage` record in `packages/lagrange_host/usage-rules/hosts.md`, and add the entry to `packages/lagrange_host/CHANGELOG.md`. Verify `mix precommit`'s `package_surface` and `host playbook` steps pass. {no-behavior: documentation} {tokens: 15000} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate cover-every-guest-in-the-host-backup-and-drill --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
