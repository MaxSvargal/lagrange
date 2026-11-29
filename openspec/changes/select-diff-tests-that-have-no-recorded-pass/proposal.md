## Why

A product that selects its precommit tests by the diff reruns the whole
diff selection when the loop gates the same tree again. The pass store
already knows which of those files passed on this tree, but the diff modes
never read it:

- `Gatehouse.Tests.Affected.choose/3` reads the store only when neither
  `--since` nor `--since-base` is given
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:263-282`). The
  `--since-base` branch returns the diff selection from the fork as it is
  (`packages/gatehouse/lib/gatehouse/tests/affected.ex:287-299`), and so does `--since` (`packages/gatehouse/lib/gatehouse/tests/affected.ex:302-319`).
- The recorder writes a pass for every file of a diff run too: the lanes set
  `GATEHOUSE_TEST_PASSES` for any selection
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:235`), and
  `Closure.unpassed_in/3` already drops the files whose key has a pass
  (`packages/gatehouse/lib/gatehouse/tests/closure.ex:635-641`).

RESHER change `220-rerun-only-unpassed-test-files-on-the-same-tree`,
design.md D3 (request P1), needs exactly this: after RESHER change 203 its
precommit step is `mix gatehouse.affected --since-base`, and task 4.1 of 220
waits for a flag that intersects the diff selection with the files that have
no recorded pass. MEASURED 2026-11-23 in 220's design: 38 reruns of the same
tree in five days cost 42.2 h of ExUnit, median 3915 s, with a median of 3
failed tests before the rerun.

## What Changes

- `mix gatehouse.affected --unpassed` (`testing/FR-1504`): with `--since REF`
  or `--since-base`, the diff selection keeps only the files whose current
  key has neither a recorded pass nor a recorded whole-file skip. With no
  fork, the every-test selection of `testing/FR-1375` is reduced the same
  way. Alone, `--unpassed` is the default selection and changes nothing.
- `--explain` prints, for each file the flag dropped, `recorded pass` or
  `recorded skip`, and the count line says how many the flag dropped.

## Non-Goals

- Changing what a key holds or how a pass is recorded.
- Making `--unpassed` the default of the diff modes: a product opts in.
- Sharing the store between clones (draft
  `share-the-test-pass-store-across-a-hosts-seats`, same branch).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1504`, the diff selection minus recorded
  passes.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/affected.ex` (`@switches`,
  `choose/3`), the `mix gatehouse.affected` moduledoc.
- A product's `precommit` alias can name `gatehouse.affected --since-base
  --unpassed`; nothing changes for one that does not.
