## 1. Fix

- [ ] 1.1 Set the `:usage_rules` step's fix to `{:run, "MIX_ENV=dev mix usage_rules.sync --yes"}` and update the assertions that name it; oracle: `verification/FR-990/S2`
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/usage_rules_test.exs` green, placing `verification/FR-990/S1`, `verification/FR-990/S2`, `verification/FR-990/S3` and `verification/FR-990/S4`.
  Verify: `cd packages/lagrange_gen && MIX_DEPS_PATH="$PWD/../../deps" mix test test/mix/lagrange_gen_install_test.exs` green, placing `verification/FR-990/S5`.
- [ ] 1.2 Name the new fix text in `packages/gatehouse/CHANGELOG.md`; oracle: the entry names `verification/FR-990` {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
