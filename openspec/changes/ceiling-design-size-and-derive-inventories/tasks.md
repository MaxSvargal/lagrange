## 1. Design bytes

- [x] 1.1 Add `design_bytes:` to the `openspec:` settings and measure each open change's `design.md` in the `bytes:` step, ending `warned` over the limit; verify `verification/FR-994/S1` and `S2`; oracle: without the setting, nothing is reported.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/design_bytes.ex -- widened the glob from `changes/*/design.md` to `changes/**/design.md`, so archived designs are measured
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/design_bytes_test.exs -- "an archived design is not measured"
- [x] 1.2 Make `mix gatehouse_openspec.install` write `design_bytes: 49_152`; verify `verification/FR-994/S3`.
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse_openspec.install.ex -- dropped the `[:openspec, :design_bytes]` put from `configure/1`
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_install_test.exs -- "an install sets the default design limit, in a fresh section or an existing one"

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate ceiling-design-size-and-derive-inventories --strict`.
