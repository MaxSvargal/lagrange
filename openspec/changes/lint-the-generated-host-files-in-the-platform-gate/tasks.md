## 1. Render and lint

- [ ] 1.1 Write `deployment/FR-1945/S2` first in `packages/lagrange_host/test/generated_host_lint_test.exs` (`@moduletag :local_play`) over `packages/lagrange_host/test/fixtures/site_cohost` as it is; red today, which renders no `allocation.yml` and no `extensions.yml`. Then add two tenants with domains, one extension, a loop play and a product role to the fixture by design D1. Verify the file passes S2's check of the full fixture. {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/test/fixtures/site_cohost -- drop the extension: S2 fails naming `extensions.yml`
  Oracle: a check of `site.yml` alone passes S2 and renders no allocation.
- [ ] 1.2 Write `deployment/FR-1945/S1` first in the same file with the lint of design D2; red on a base whose `yaml_scalar/1` writes JSON lists, green once the hotfix of `hotfix/copies-fp-1204` is on main. Verify the file passes, and fails with the hotfix reverted locally. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/lib/lagrange_host/playbook.ex -- `yaml_scalar/1` back to `JSON.encode!/1` for lists: S1 fails naming `allocation.yml` and `yaml[commas]`
  Oracle: linting with Axonn's `.ansible-lint`, which excludes `extensions.yml`, passes a fault in `extensions.yml`.

## 2. The gate step

- [ ] 2.1 Run the test from the `ansible_lint` step in `ops/lib/gates.ex` after `ops/scripts/ansible-lint.sh`, by design D3, and name it in `docs/agents/gates.md`. Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.2} {no-behavior: gate wiring and documentation} {tokens: 8000} {tier: standard}
