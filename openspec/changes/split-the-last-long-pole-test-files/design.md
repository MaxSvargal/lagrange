## Context

`Gatehouse.Tests.Lanes` plans the `affected` step as items, one test file
each, merged when small (`testing/FR-1331`) and bounded by their recorded
times (`testing/FR-1243`, `testing/FR-1303`). A file with many slow tests
is one item whatever the lane count, so it bounds the step. The four files
of the proposal boot git repositories (`Gatehouse.GitFixture`), shell
fakes or a mix project per test in `tmp_dir`, so their time is spread over
their tests. `host_probe_loop_test.exs` holds about 190 lines of fixtures
(fake tool scripts, a declaration writer) before its first describe;
`loop_host_unit_restart_test.exs` about 175. `lagrange_host` compiles
`test/support` in test; gatehouse loads its `test/support/*.exs` from
`test_helper.exs`.

## Evidence

- Mac duration store, median of samples per file (MEASURED 2026-11-18,
  load-inflated): `githooks_commit_gate_test` 514 s,
  `host_probe_loop_test` 137 s, `loop_host_unit_restart_test` 115 s.
- dev1 `prepush-7ae68a9f.log` (2026-11-17), "serial work that bounded the
  step": `gatehouse_install_test.exs` 120 s (sync); `prepush-939c62e1.log`:
  119 s.
- Test counts and async flags read from the four files at this change's
  base.

- MEASURED 2026-11-23, dev1 duration store
  `/home/dev1/loops/lagrange/.git/lagrange-test-durations` (read only,
  10,398 tests, 23,452 s in all). Of the 30 slowest tests (6,934 s, 30% of
  all recorded test time), the files this change splits hold:
  `githooks_commit_gate_test.exs` "a green commit is made and records an ok
  verdict on its tree" 643 s and "a red step refuses the commit and records
  the red verdict" 615 s; `gatehouse_install_test.exs` "a new Phoenix
  project the installer leaves a new Phoenix project gated" 224 s;
  `loop_host_unit_restart_test.exs` FR-284/S1 52 s. The others in the 30
  are the scratch builds of `ops/test/test_kit_build_test.exs` (880 s) and
  `ops/test/test_kit_reaches_the_test_build_test.exs` (990 s), taken up by
  the draft `seed-scratch-mix-builds-from-a-dependency-build-per-lock`,
  and the four `lanes_one_compile_runs_N_test.exs` (251 to 338 s each).

## Goals / Non-Goals

**Goals:** no file of the four is an item longer than about half of today's.

**Non-Goals:** those of the proposal.

## Decisions

**D1. Split by test group, not by count.** Parts follow describes (one
requirement's scenarios together), so a red part still names one
requirement. `githooks_commit_gate_test` has no describes: its six tests
go in three pairs (red refusal and green record; standing verdicts; unstaged
edit and no actor).

**D2. Shared fixtures move to a support module.** Each package's existing
support convention: `packages/lagrange_host/test/support/host_probe_fixture.ex`
and `unit_restart_fixture.ex` (compiled), and in gatehouse a
`test/support/*.exs` loaded by `test_helper.exs`. The fixtures move
unchanged; parts import them.

**D3. A guard reads the parts' names.** `packages/gatehouse/test/gatehouse/split_parts_test.exs`
lists, per original, the test names of the base and reads the parts with
`Code.string_to_quoted/1`, asserting S1 and S3. The fixed list is the
contract; editing a part's test name means editing the list in the same
commit.

**D4. The install file waits.** `run-the-sync-test-modules-async-and-split-the-long-poles`
edits `gatehouse_install_test.exs`; its split (task 2.4) starts after that
change is on main, on its new text.

## Risks / Trade-offs

- [Each part pays the boot cost again] -> a part's setup is a temporary
  directory and fixtures, under a second; the item boot overhead
  (`boot_overhead_test.exs`) is a few seconds against minutes saved.
- [Small parts are merged back] -> the floor of `testing/FR-1331` merges
  only items under it; these parts stay above it on recorded times (S2).
- [Sync parts in one merged BEAM run in sequence] -> they are above the
  floor, so each is its own BEAM.

## Reuse record

- `Gatehouse.GitFixture`, `Gatehouse.Tests.TmpDir`, `LagrangeHost.LoopHostCase`: reused by the parts.
- The split shape of `testing/FR-1337` (parts that together assert the base's checks): followed.
- No new library code.

## Forward review

### Related changes

- `run-the-sync-test-modules-async-and-split-the-long-poles` (depends: owns the install file until on main).
- `spend-the-prepush-on-what-changed` task 5.1 (the two loop host files; same method).
- `start-the-long-poles-first` (starts whatever poles remain first).
- `record-test-durations-with-the-host-load` (the baseline reads better with factored samples; not required).

### Options

Two-way door: test files only.

### Load and time budget

Same CPU work plus a few seconds of boot per part; wall time falls as in
the proposal's Metric.

### Complexity

Unchanged per test.

### Resource bounds

Up to nine parts instead of four files may run at once; each uses its own
`tmp_dir`.

### Recursion and re-entry

None.

### Failure and degraded mode

A red part names its own file; the guard of D3 fails when a test is lost
or duplicated.

### Security and tenancy

n/a: tests only.

### Public interface

None.

### Observability

The durations store gets a row per part; the original's rows age out.

### Second and third step

The next files on the Mac store list (`loop_host_green_retry_test`,
`host_cohost_test`) split the same way when they bound the step.

### Grounding

The four files and their headers; `packages/lagrange_host/mix.exs`
(`elixirc_paths`); `packages/gatehouse/test/support/`; prepush profile of
2026-11-18.
