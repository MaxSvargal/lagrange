## Why

The gate packages start a child `mix` in 23 places in 21 files and build
its environment by hand at each one (MEASURED 2026-11-24 on `526adf831`).
Which inherited `MIX_*` variables the child keeps is decided per site, and
the sites disagree:

- `packages/gatehouse/lib/gatehouse/commit_gate.ex:135` unsets
  `MIX_BUILD_PATH`, `MIX_BUILD_ROOT`, `MIX_LOCKFILE` and `MIX_EXS` and sets
  `MIX_DEPS_PATH`; `packages/gatehouse/lib/gatehouse/mutation/runner.ex:232`
  and `packages/gatehouse/lib/gatehouse/tests/reach_replay.ex:363` do the
  same with `false` for `nil`.
- `packages/gatehouse/lib/gatehouse/handback.ex:229` and
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:242` also
  unset `MIX_DEPS_PATH`.
- `packages/gatehouse/lib/gatehouse/usage_rules.ex:12` unsets only
  `MIX_BUILD_PATH`.
- `packages/gatehouse/lib/gatehouse/tests/load.ex:109`,
  `packages/gatehouse/lib/gatehouse/tests/time_budget.ex:183` and
  `packages/gatehouse/lib/gatehouse/gates.ex:1724` set `MIX_ENV` and
  inherit every build variable of the caller.
- `packages/gatehouse/lib/gatehouse/compile_connected.ex:32` sets both
  paths to the root's.

The executable is found five ways: a bare `"mix"`,
`System.find_executable("mix") || "mix"` (`base_refresh.ex:73`,
`heavy_run/pull.ex:230`), `|| raise` (`mutation/runner.ex:259`), a shell
`exec` (`tests/lanes.ex:1957`) and a setting (`lagrange@a7591eb54:packages/gatehouse/lib/gatehouse/seat.ex:233`,
`open_spec/warm.ex:175`).

A child that inherits a caller's `MIX_BUILD_PATH` compiles into the
caller's build. Lane notes on the loop host recorded that kind of red in
November 2026: a package test run from a root build left `_build/test`
unusable for the commit hook, and base reds traced to an inherited
`MIX_BUILD_PATH`. Nothing in the code says which
isolation a site wants, so a reader cannot tell a deliberate inherit from
a forgotten one, and a new site copies whichever it read last.

No open change owns this. `run-the-sync-test-modules-async-and-split-the-long-poles`,
`start-loop-worktrees-from-a-warm-build` and
`stop-unstartable-test-lanes-and-compile-each-directory-once` each set a
build path for their own run; none gives the gates one builder.

## What Changes

- **`Gatehouse.ChildMix`** (`gates/FR-078`), a public module with
  `env/2`, `cmd/3` and `executable/1`. A site names its isolation,
  `:inherit`, `:own_build` or `:own_build_and_deps`, instead of listing
  variables.
- **The 23 sites call it with the isolation they have today.** The
  environment each child receives is byte for byte the same; the
  `usage_rules.ex` and `compile_connected.ex` variants pass their extra
  rows explicitly.
- **A source rule keeps it that way.** `mix_through_one_module` reports a
  `System.cmd` of `mix` in `packages/gatehouse*/lib` outside
  `Gatehouse.ChildMix` unless `ops/seams.exs` lists the file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: the gate packages start a child `mix` through one module
  (`gates/FR-078`).

## Impact

- `gatehouse`: new `lib/gatehouse/child_mix.ex` and its test; the 23 sites;
  a rule beside `req_through_http`; `api.snapshot` gains the module.
- `ops/seams.exs`: a `mix_through_one_module` row (empty when every site
  moves).
- No child sees a different environment, argv or working directory.

## Non-Goals

- Choosing one isolation for every purpose. The table in design.md is the
  evidence for that decision; making `load.ex` or `time_budget.ex` stop
  inheriting `MIX_BUILD_PATH` changes behaviour and is a change of its own.
- The lane runner's per-lane environment (`Gatehouse.Tests.Lanes`), which
  lanes build from their table; only its compile call moves.
- `lagrange_loop` and `ops/lib` callers.

## Consumers

- `gatehouse` and `gatehouse_openspec` are the callers; each product's gate
  runs the same children with the same environment.
  Cost: one module, its test, one source rule and one seam row.
  Escape hatch: a file listed in the seam row with a reason.
