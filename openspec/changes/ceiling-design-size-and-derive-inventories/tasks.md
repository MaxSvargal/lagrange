## 1. Design bytes

- [ ] 1.1 Add `design_bytes:` to the `openspec:` settings and measure each open change's `design.md` in the `bytes:` step, ending `warned` over the limit; verify `verification/FR-994/S1` and `S2`; oracle: without the setting, nothing is reported.
- [ ] 1.2 Make `mix gatehouse_openspec.install` write `design_bytes: 49_152`; verify `verification/FR-994/S3`.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate ceiling-design-size-and-derive-inventories --strict`.
