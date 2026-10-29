## 1. Expire

- [x] 1.1 The `deprecations` step. Verify: tests keyed `testing/FR-300/S1`, `S2`; oracle: the function name in the report.
  - Decided 2026-10-29: the check reads `@doc deprecated:` and `@moduledoc deprecated:` as well as `@deprecated`, so a shim a framework package still calls internally can carry its date without a compile warning breaking `--warnings-as-errors`.
  - Decided 2026-10-29: the step reports in `precommit` and runs `--fail-after 30` in `prepush`; a function generated with `unquote` is named by its module.
- [x] 1.2 Dates on the shims `split-the-platform-package` and `install-extensions-with-igniter` add. Verify: the step reports none. {no-behavior: attributes}
  - Decided 2026-10-29: the split's shims are the config fallbacks `Lagrange.Config.moved_env/3` and `moved_key_checks/2`, which billing and storage call; they carry `@doc deprecated:` with 2026-12-31, the date the effects shims already name. `lagrange_platform` has no `lib`, so it carries no attribute.
  - Decided 2026-10-29: `install-extensions-with-igniter` is not implemented yet (no `lagrange.install` alias exists), so it has no shim to date; that change adds its own with a date when it lands.
