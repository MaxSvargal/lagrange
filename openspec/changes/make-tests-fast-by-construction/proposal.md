## Why

The owner asked on 2026-11-07 to make `prepush` faster without losing
reliability, and for tests that stay fast: structure, not advice. Speed
advice already exists and has not kept the suite fast. `testing/FR-014`
and `FR-015` report a slow file or a slow run and never fail one
(`Gatehouse.Tests.Speed` reads a `wall` row and the two-second threshold
and returns findings that only report). The hygiene rules say what to use
in place of a sleep, and `LagrangeTestKit.Events.assert_event/2` answers
only the case where the code under test emits an event.

What the tree holds, MEASURED 2026-11-07 with `git grep` on the base
`71398acf6` (counts of lines, not of modules, and no test was run):

- 245 lines say `async: false` and 995 say `async: true` across the
  package and ops test trees. The kit's cases (`LagrangeTestKit.DataCase`,
  `LagrangeTestKit.ConnCase`) leave `async` to each `use`, so a module that
  says nothing runs alone by ExUnit's default.
- 7 lines call `Process.sleep` or `:timer.sleep` in a test.
- 31 lines call `setup_all`, in a tree of 705 modules that `use ExUnit.Case`.

The cost of the heavy files is in the gate's log: `host_cohost_molecule_test.exs`
took 733 s to 1238 s and `host_kernel_only_molecule_test.exs` 813 s to
1130 s in the owner's prepush of 2026-11-06 (see `slim-the-docker-tier`),
and each of them builds one container per `molecule test`.

Three gaps keep tests from staying fast:

- **The default is slow.** A new test is serial unless its author thinks
  to say otherwise, builds its fixture per test unless the author knows to
  share it, and waits with a sleep or a hand-written loop unless the author
  knows the one helper that fits.
- **Nothing refuses a slower file.** A file that gets slower shows up as a
  line in a report. The ratchets in this repository (`complexity.ceiling`,
  `test.ceiling` hygiene rows) fail a diff that makes a count worse, and a
  test's time is not one of them.
- **A file that stays slow is not followed up.** Nothing turns a file that
  stays over its budget into work.

## What Changes

- **The kit's defaults are the fast ones.**
  - Its cases default to `async: true`, and a module that opts out says why
    (`testing/FR-1098`).
  - `LagrangeTestKit.Within.until/2` waits for a state with a deadline and
    no fixed sleep (`testing/FR-1099`).
  - `LagrangeTestKit.Fixtures.once/2` builds an expensive fixture once per
    module in `setup_all`, and a hygiene rule finds a context-free `setup`
    that rebuilds one for each test (`testing/FR-1100`).
  - `LagrangeTestKit.Converged` opens one converged container for a module
    and runs each check against it, for the heavy tiers
    (`testing/FR-1101`; `slim-the-docker-tier` is its first user).
- **A test's time is a ratchet (`testing/FR-1102`).** A `time.ceiling` file
  beside each package's `test.ceiling` holds a row per tier for the tier's
  total wall time and a row per slow file for its median. The rows only
  fall; raising one needs a `# change:` tail, as every keyed ceiling does.
- **A slower file is refused at hand-back (`testing/FR-1103`).** A
  hand-back whose diff makes a file slower than its row is refused. The
  refusal names the file, the measured time and the row, and ends with
  a `fix:` line from `priv/refusal_fixes.tsv`, so the friction ledger
  counts it like any other refusal. A file that is over only under load is
  rerun alone first.
- **Slow files are reported and followed up (`verification/FR-1150`).**
  The weekly report lists the slowest files. A file that stays over its
  row for a week appends a `slow` row to the lesson journal, and the
  existing promotion turns it into a speed-up draft within the weekly cap
  of drafts.

## Non-Goals

- Fixing the slow files that exist. `slim-the-docker-tier` takes the Docker
  and Molecule files; the weekly follow-up takes the rest one at a time.
- A new report, a new draft writer or a new promotion rule. The weekly
  report is `report-cost-speed-and-quality-each-week`, the journal and its
  cap are `learn-from-each-incident`, and the draft path is
  `learn-agent-practices-from-run-metrics`. This change adds one signal to
  them.
- Making a flaky test pass. Rerun-alone only separates load from a slow
  file; flakes stay with `keep-one-flake-ledger-and-owned-quarantines`.
- Failing the default `mix test` on a slow file. The refusal is at
  hand-back, where the trial merge and the rerun are cheap to afford.
- Rewriting every `async: false` module at once. The ratchet only lets the
  count fall.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1098` to `testing/FR-1103`.
- `verification`: adds `verification/FR-1150`.

## Impact

- `packages/lagrange_test_kit`: the async default in `DataCase` and
  `ConnCase`, and new `LagrangeTestKit.Within`, `LagrangeTestKit.Fixtures`
  and `LagrangeTestKit.Converged`.
- `packages/lagrange_gen`: `LagrangeGen.TestHygiene` gains the rules
  `sync_no_reason` and `setup_rebuilds`, and its `sleep` rule names
  `Within.until/2` for a wait with no event.
- `packages/gatehouse`: `Gatehouse.Tests.Speed` and the recorder read
  `time.ceiling`; a new gate step `time_budget`; `Gatehouse.Handback` sets
  the variable the step reads; `priv/refusal_fixes.tsv` gains the rows.
- `.gatehouse.exs`: `**/time.ceiling` joins the keyed ceiling kind.
- Every package's `time.ceiling`: a new file.
- `docs/agents/testing-tiers.md`: one section, "Speed", the four helpers
  and the ratchet.
