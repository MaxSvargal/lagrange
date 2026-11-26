## Why

`mix.lock` is a global of the affected run: `globals: ["mix.lock", "config/**"]`
in `packages/gatehouse/lib/gatehouse/tests/settings.ex:88`, and
`Gatehouse.Tests.Closure.build/2` hashes every global into every test's
closure (`packages/gatehouse/lib/gatehouse/tests/closure.ex:91`). A product's
pin bump changes one line of `mix.lock`, so every closure key changes and
the affected run selects the whole suite, however small the pinned diff.

## Evidence

- 2026-11-23, Axonn pin to Lagrange `1bdac04a6`: the pinned range changed 7
  files of `lagrange_hosting` and 2 of `lagrange_loop`. The affected run of
  that prepush on host 217 selected 1900 of 1900 test files, ran 3214 s at
  load 29.23 over its ceiling of 24, and reran.
- Most of those files load no module of either package. Axonn's hotfix sat
  behind the whole suite twice on the same day.

## What Changes

- **A lock change selects by the dependencies it changed
  (`testing/FR-1494`).** `mix.lock` stops being a global. The affected run
  reads the old and new lock, and for each changed entry selects the test
  files whose closure references a module of that dependency. For a git or
  path dependency whose two revisions are both at hand, it selects only the
  files whose closure references a module defined in a file the range
  changed. When a revision is missing, or the entry is a Hex package, every
  test of an app that depends on it is selected.
- `config/**` stays a global.

## Non-Goals

- No change to closure keys of source files, or to the recorded pass store.
- No selection by function or line inside a changed module.
- No change to the full from-scratch run (`testing/FR-1131`), which still
  runs every file.

## Capabilities

### New Capabilities

- `testing/FR-1494`: a lock change selects by the dependencies it changed.

### Modified Capabilities

- `testing/FR-002`: S2 keeps `config/` as a global; `mix.lock` no longer is.

## Impact

`packages/gatehouse` (closure, settings, affected selection) and its tests.
Every product that pins Lagrange takes it on its next pin.

## Metric

Test files selected by a pin bump whose range touches two packages: 1900 of
1900 on 2026-11-23; target the files whose closure references a changed
module, plus every file of the apps a Hex change reaches.
