## 1. The scenario

- [ ] 1.1 Add the fixture product (`ops/host.exs` naming a guest, inventory, `tools.pin`, `requirements.yml`) and its scenario files (D1, D2, D3). Verify `deployment/FR-285/S1` with `test/site_cohost_molecule_test.exs`. Oracle: with 108af2950's register rename reverted, the second converge or the read-back fails. {tier: standard}
- [ ] 1.2 Fix in its role each failure the first runs find.

## 2. Gates

- [ ] 2.1 `mix precommit` and `mix openspec.check` green; the scenario passes once on the final head.
