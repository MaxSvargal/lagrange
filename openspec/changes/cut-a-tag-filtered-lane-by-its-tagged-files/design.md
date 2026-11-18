## Context

See proposal.md, Why. `Gatehouse.Tests.Lanes.affected_lanes/4` gives each
base lane the selected files of its directory (`Affected.lane_files/4`) and
cuts them by recorded file time (`testing/FR-1243`, `testing/FR-1304`). A
lane's `--only` args were passed through untouched, so the cut never knew
the lane runs a few tests of a few files. RESHER tags its storage tests
through a case template option (`use StorageBehaviourCases, tag: :storage`)
and its browser tests through `@moduletag` inside a case template's
`__using__`, so a read of the test file's own `@tag` lines misses both.

## Goals / Non-Goals

**Goals:** a tag-filtered lane starts no BEAM for a file that cannot hold
its tests, never drops a file that can, and is never red with every test
passing.

**Non-Goals:** an exact tag index; recording tags from runs.

## Decisions

- **D1. Cut by the files that can hold a tagged test, read from source.**
  A file is kept when it names TAG as an atom or keyword key (`:TAG`,
  `TAG:`), or when a file of its closure (the graph the selection already
  built, `Affected.graph/2`), other than a test helper, both sets a tag
  (`@moduletag`, `@describetag`, `@tag`) and names TAG. The first rule
  catches a test's own tag and a template's tag option; the second a
  template that tags the modules using it. The helper is skipped because it
  names the filtered tags in `ExUnit.configure(exclude: ...)` and sets none.
  A filter on a tag ExUnit sets on every test (`test`, `file`, `location`,
  ...) narrows nothing. *Alternative:* parse the file's own `@tag` lines, as
  the product tables' `held/2` does. Rejected: it drops RESHER's storage
  and browser tests, which are tagged by templates.
- **D2. An item whose filter selected no test passes.** D1 is conservative:
  RESHER's `health_test.exs` names `storage:` in a map and holds no storage
  test, so it stays. ExUnit then exits 1 with "The --only option was given
  to "mix test" but no test was executed", a line it prints only when no
  test failed. `OnlyTags.status/3` reads that line and turns the exit into
  0 for an item that names test files and filters with `--only`. A failed
  tagged test still exits 2 and stays red. *Alternative:* D2 alone, which
  is exact. Rejected as the only fix: it starts a BEAM for every file cut
  into the lane, five in the RESHER run, each paying the suite's start.
- **D3. Small in `Lanes`.** The logic lives in `Gatehouse.Tests.OnlyTags`;
  `affected_lanes/4` and `run_lanes/3` each call it once, so other lanes
  editing `lanes.ex` merge cleanly.
