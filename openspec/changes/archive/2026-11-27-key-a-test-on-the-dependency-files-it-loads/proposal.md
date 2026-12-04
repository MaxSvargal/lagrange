## Why

The root `mix.lock` is part of every test's key:
`keyed?/2` in `packages/gatehouse/lib/gatehouse/tests/settings.ex:177`.
`testing/FR-1494` selects by what a pin changed only under `--since` and
`--since-base`. Prepush runs `test.affected` in its unpassed mode
(`ops/lib/gates.ex:228`), which runs every test whose key has no recorded
pass, so a pin bump still changes every key and still runs the whole suite.

## Evidence

- 2026-11-23, Axonn pin to Lagrange `1bdac04a6`: 1900 of 1900 test files ran
  on host 217 for 3214 s at load 29.23 over its ceiling of 24, and reran. The
  hotfix waited behind the whole suite twice.
- The FR-1494 lane's hand-back, 2026-11-23: with the lock kept in every key,
  the prepush path is unchanged; with the lock out of the keys and nothing in
  its place, a pass recorded under an older lock would survive a pin bump.

## What Changes

- **A test's key holds the dependency files its closure loads
  (`testing/FR-1501`).** The root `mix.lock` leaves the keys. In its place a
  test's key holds, for each dependency module its closure references, the
  content hash of the file that defines it at the locked revision, and the
  lock entry of each Hex dependency an app of the test reaches. A pin bump
  then changes only the keys of tests that load a changed file.
- **A template beside a module counts as that module's file.** A changed
  `.heex` or `.eex` file of a dependency counts as a change of the module
  whose `.ex` file sits beside it or embeds it, so a template edit reaches the
  tests that render it.
- The stale `mix.lock` entries in `globals:` of `gatehouse.install`,
  `lagrange_gen/priv/base/.gatehouse.exs` and the kernel starter template are
  dropped.

## Non-Goals

- No selection by function or line inside a changed module.
- No change to the full from-scratch run (`testing/FR-1131`).

## Capabilities

### New Capabilities

- `testing/FR-1501`: a test's key holds the dependency files its closure loads.

## Impact

`packages/gatehouse` (closure keys, settings, locks) and the three templates.
Every product that pins Lagrange takes it on its next pin; its first prepush
after the pin rebuilds every key once.

## Metric

Test files a prepush runs after a pin bump whose range touches two packages:
1900 of 1900 on 2026-11-23; target the files whose closure loads a changed
dependency file, plus the apps a Hex change reaches.
