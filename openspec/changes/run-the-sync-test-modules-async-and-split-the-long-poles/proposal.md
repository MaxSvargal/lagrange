## Why

ExUnit runs one module's tests in series and runs the `async: false`
modules alone, after the async set, so serial work sets the wall of a
suite item. In the dev1 full suite of prepush 7ae68a9f (2026-11-17) the
gatehouse-6of6 item ran 814 s, 514 s of it sync; lagrange_gen ran 423 s,
400 s sync; lagrange_kernel 299 s, 220 s sync; and ops-rlast-1of2, which
holds `test_kit_build_test`, 360 s, all of it sync. On the Mac the
durations store (2026-11-17) holds 757 s of sync module time for
gatehouse over 63 files, against 712 s async; gatehouse items are 70 to
90% sync. Most `# Sync:` reasons are node-wide overrides a test could
hold for itself: the gatehouse root and heavy-run port in the one
`:gatehouse, :overrides` env key, loopback ports found by closing a probe
(12 gatehouse files, about 277 s), and the working directory, Mix shell
and `PATH` the in-process upgrade task reads (7 lagrange_gen files,
about 44 s).

Two single tests are long poles of their own: `test_kit_build_test`
compiles a scratch product in test and then in prod in one test (148 s
on the Mac, 312 s sync on dev1), and `lanes_one_compile_test` runs 20
stale-protocol runs in one test (110 s median, one test about 100 s).
When the slowest item sets the step wall (`wall_bound_seconds` 2658 of
3292 s on land/1117c), shortening them cuts the wall directly.

Source: the test speed research of 2026-11-17, sections 1.5 and 1.6, over
the Mac lane logs, the durations store and the dev1 prepush logs
(design.md, Evidence).

## What Changes

- **Gatehouse seams scoped to a test.** `Gatehouse.Config` gains a
  scoped override, read by the test process and the processes it starts,
  invisible to other tests, ended with the test (`testing/FR-1333`).
- **Loopback ports from one allocator.** The gatehouse test support
  hands each caller in a node a port block no other caller of the run
  holds (`testing/FR-1334`).
- **An in-process upgrade reads its product from the test.** The
  lagrange_gen upgrade entry takes the product directory as an option
  and starts its commands there, with the environment and executables of
  `Lagrange.Env` (`testing/FR-1335`).
- **Module by module conversion**, ordered by measured sync seconds:
  gatehouse first, then lagrange_gen, then lagrange_kernel through the
  existing `testing/FR-025` and `testing/FR-049` seams. A module that
  cannot run async safely keeps `async: false` with a one-line `# Sync:`
  reason. The serial counts fall to a target per package
  (`testing/FR-1336`).
- **The long poles split.** The `testing/FR-928/S3` check runs as one
  async module per environment (`testing/FR-1337`); the
  `testing/FR-1229/S3` race check keeps its 20 runs, split over async
  modules of five runs each (`testing/FR-1338`).

## Non-Goals

- No assertion is weakened or removed, and no repetition count, property
  run count or fixture case is lowered.
- The gate runner: `Gatehouse.Tests.Lanes` scheduling, admission and item
  planning, which `lane/test-lanes-fast` and `lane/merge-small-test-items`
  change. A conversion that needs a runner option waits for them (design
  D7).
- Engine, loop, model_access and host sync modules: a later change, with
  the same seams.
- The local_play tier modules (`loop_host_prepush_test` and its kind).
- Product test kit seams: `testing/FR-025` and `testing/FR-049` stay as
  they are and are used, not changed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-isolation`: `testing/FR-1333` to `testing/FR-1336` (added).
- `testing`: `testing/FR-1337` and `testing/FR-1338` (added).

## Metric

The base counts are those `Gatehouse.Tests.SuiteChecks.counts/1` reads at
76cb64beb; the seconds are those of the Why.

| Package | Serial modules | Sync seconds, Mac durations store | Sync seconds, dev1 full suite item |
|---|---|---|---|
| gatehouse | 47 to at most 24 | 757 to at most 380 | 514 to at most 260 (gatehouse-6of6) |
| lagrange_kernel | 63 to at most 55 | 64 to at most 50 | 220 to at most 180 |
| lagrange_gen | 11 to at most 4 | 52 to at most 10 | 400 to at most 100 |
| ops `test_kit_build` | 1 test to 2 async modules | 148 to at most 90 per module | 312 to at most 180 |
| gatehouse `lanes_one_compile` | 1 test to 4 async modules | 110 to at most 40 wall | not measured |

The module counts are checked by `testing/FR-1336/S1`. The seconds are
ESTIMATES until task 7.1 records them `MEASURED` in
`docs/agents/measurements.md`; the per-package `mix test` "Finished"
line (async and sync seconds) on an idle Mac is the measuring command,
with the baseline of task 0.1 beside it. Falsified by a package whose
sync seconds after the change exceed the target with its serial count at
or under the target: then the remaining sync modules, not the count, are
the bound, and the next conversion is ordered by seconds again.

## Impact

- gatehouse: `Gatehouse.Config` (the scoped override), the test support
  `Gatehouse.Ports` and about 25 test modules. No runner module.
- lagrange_gen: `Mix.Tasks.Lagrange.Upgrade` (product directory option,
  commands started there) and its upgrade tests.
- lagrange_kernel: test modules only, those whose reason
  `LagrangeTestKit.Config` or `LagrangeTestKit.Env` covers. The Igniter
  driven upgrade modules stay serial (design D6).
- ops: `test/test_kit_build_test.exs` split in two.
- `test.ceiling` `sync` rows of gatehouse and lagrange_gen.
- No product edit: RESHER, Axonn and Reelsberry get faster package suites
  with the packages.
