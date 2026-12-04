## 1. Fix

- [ ] 1.1 Set the `:usage_rules` step's fix to `{:run, "MIX_ENV=dev mix usage_rules.sync --yes"}` and update the assertions that name it; oracle: `verification/FR-990/S2`
- [ ] 1.2 Name the new fix text in `packages/gatehouse/CHANGELOG.md`; oracle: the entry names `verification/FR-990`

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
