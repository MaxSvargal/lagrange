## 1. Design bytes

- [ ] 1.1 Add `design_bytes:` to the `openspec:` settings and measure each open change's `design.md` in the `bytes:` step, ending `warned` over the limit; verify `verification/FR-994/S1` and `S2`; oracle: without the setting, nothing is reported.
- [ ] 1.2 Exclude generated regions from the measure; verify `verification/FR-995/S1`.
- [ ] 1.3 Make `mix gatehouse_openspec.install` write `design_bytes: 49_152`; verify `verification/FR-994/S3`.

## 2. Inventory

- [ ] 2.1 Add the inventory source behaviour and `mix gatehouse.openspec.inventory` with `--check`, as a step of `mix openspec.check`; verify `verification/FR-996/S1` and `S2`.
- [ ] 2.2 Add `inventory` to the region patterns of `DocRules` and `ObligationLock`; verify a rule paragraph inside an inventory region is not read as a rule.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate ceiling-design-size-and-derive-inventories --strict`.
