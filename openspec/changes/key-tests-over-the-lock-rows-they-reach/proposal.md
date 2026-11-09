## Why

The owner asked on 2026-11-07 to make `prepush` faster without losing
reliability. A pass is recorded under a key over the test's closure
(`testing/FR-003`), and `mix.lock` is one of the `tests: [globals:]`
entries of `.gatehouse.exs`, so one byte of it is in the key of every test
file. Any lock change therefore reruns every test, and every Docker and
Molecule pass that is keyed over the same inputs.

How often that happens, MEASURED 2026-11-07 with `git log` on the branch
base `71398acf6` (no test was run):

- 41 non-merge commits touched `mix.lock` in the last 30 days.
- Counting the rows each commit added or changed: 3 added no row line
  (they only removed rows), 28 changed one, 4 changed two or three, and 6
  changed four to twelve. The median is one row.
- 3 commits touched `config/` and none touched a package's
  `priv/repo/migrations` in the same 30 days.

So most lock changes move one dependency out of a lock of 133 rows, and
each one forces a full prepush. `speed-up-the-dev-loop` named this as a
non-goal ("Narrowing a `mix.lock` change to the dependencies it moved. A
lock change still reruns every test.") because narrowing a key is a
correctness risk: a key that leaves out a row a test depends on lets a
broken tree through. The risk is now bounded. `block-the-next-landing-on-a-red-full-run`
runs the whole suite with no keys after each push, so a key that was too
narrow is found within one full run and stops the next landing.

The same reasoning applies to the other globals. A global is listed
because some tests read the file in a way the closure scan cannot see, and
the cheap, safe choice was to key every test over it. The file has eight
entries (`mix.lock`, `config/**`, migrations, `splits.exs`, the ops test
helper, `lanes.ex`, `tier_lanes.ex`, `tiers.exs`). Nothing says which tests
read each one or how often each changes.

## What Changes

- **A test is keyed over the lock rows it reaches (`testing/FR-1095`).**
  The `mix.lock` entry of a key is replaced by a digest of the rows of the
  dependencies the test's packages reach. A change to any other row moves
  no key. Row order and whitespace between rows move no key.
- **What a test reaches is a superset, and it fails wide (`testing/FR-1096`).**
  The reach is the packages whose files sit in the test's closure, their
  path dependencies, and every dependency those packages declare, followed
  through the lock rows to their own dependencies. A `mix.exs` the scan
  cannot read, or a dependency with no lock row, widens the key to the whole
  lock and says why. A gate step compares the scan with `mix deps` for each
  package, so a scan that drifts from Mix fails before it can hide a row.
- **Each global says who reads it (`testing/FR-1097`).** `mix gatehouse.globals`
  lists every global with the commits that touched it in the last 30 days
  and the tests it re-keys. A global may declare a scope narrower than all
  tests, but only with a ledger row holding the injected fault and the
  failing files that prove no test outside the scope fails. The full run of
  `block-the-next-landing-on-a-red-full-run` replays each row.

## Non-Goals

- Making a key cover less of a test's Elixir closure. Only the lock and the
  globals change.
- Changing how a pass is recorded or stored (`testing/FR-003`), or the
  Molecule scenario key (`testing/FR-1072`). A Molecule key that includes
  the lock takes the narrowed slice through the same function.
- Removing `mix.lock` from the gate's other checks: the dependency audit
  and the unused-entry check still read the whole file.
- Narrowing `config/**` by default. The measurement in task 1.1 decides
  whether it is worth a scope; three commits in 30 days suggest it is not.
- A faster dependency compile. A lock change still recompiles what it
  moves.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1095` to `testing/FR-1097`.

## Impact

- `packages/gatehouse`: `Gatehouse.Tests.Closure` (the global entry of a
  key), `Gatehouse.Tests.Settings` (a global with a `scope:`), a new
  `Gatehouse.Tests.LockSlice`, a new `mix gatehouse.globals` task and a gate
  step that compares the scan with `mix deps`.
- `.gatehouse.exs`: the `tests: [globals:]` entries that gain a scope. A
  protected path only in the sense that a person approves the scope rows.
- `ops/baselines/globals_scope.tsv` (new): one row per narrowed global.
- `docs/agents/gates.md` and `docs/agents/testing-tiers.md`: how a key is
  built, in one line each.
