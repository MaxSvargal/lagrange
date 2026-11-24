## ADDED Requirements

### Requirement: `gates/FR-078` - the gate packages start a child mix from one environment builder

The `gatehouse` and `gatehouse_openspec` packages SHALL start a child `mix` through `Gatehouse.ChildMix`, naming one isolation: `:inherit` keeps every `MIX_*` variable of the caller, `:own_build` unsets `MIX_BUILD_PATH`, `MIX_BUILD_ROOT`, `MIX_LOCKFILE` and `MIX_EXS`, and `:own_build_and_deps` also unsets `MIX_DEPS_PATH`. The `mix_through_one_module` source rule SHALL report a file of those packages' `lib` that starts `mix` itself, unless the `mix_through_one_module` row of the seams file lists it.

#### Scenario: an own build drops the caller's build {#gates/FR-078/S1}
- **GIVEN** a caller whose environment holds `MIX_BUILD_PATH=/tmp/a` and `MIX_DEPS_PATH=/tmp/d`
- **WHEN** `Gatehouse.ChildMix.env(:own_build, mix_env: :test)` is built and a child prints its environment
- **THEN** the child has `MIX_ENV=test` and `MIX_DEPS_PATH=/tmp/d` and no `MIX_BUILD_PATH`, and with `:own_build_and_deps` it has neither path

#### Scenario: extra rows win {#gates/FR-078/S2}
- **GIVEN** `env(:own_build, deps: "/r/deps", extra: [{"MIX_DEPS_PATH", "/x"}])`
- **WHEN** the list is built
- **THEN** it ends with `{"MIX_DEPS_PATH", "/x"}` after `{"MIX_DEPS_PATH", "/r/deps"}`, so the child reads `/x`

#### Scenario: an inline child mix is reported {#gates/FR-078/S3}
- **GIVEN** a file under `packages/gatehouse_openspec/lib` calling `System.cmd("mix", ["compile"])` and not listed in the seams row
- **WHEN** the source rules run
- **THEN** `mix_through_one_module` names the file and line, and listing the file clears it
