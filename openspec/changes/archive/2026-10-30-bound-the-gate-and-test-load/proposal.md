## Why

On 2026-10-30 a machine froze under the gates: seven test lanes ran 28 cases
each against a 21-case budget, `package_repeat` started three `mix test` VMs
per changed package with no bound, `boundary.packages` ran seven forced
compiles beside the other precommit steps, and a test left a symlink back
into its checkout that a root-wide glob then walked. The research report
(findings F1-F15) measured each. Fixed lane counts tuned for one machine are
both too many on a laptop and too few on a large host, so the gates size
their load from the machine they run on and refuse to grow it unseen.

## What Changes

- One resource budget, computed at run time from the CPU count scaled by
  its idle share (the load average reads high under disk indexing), the
  available memory, the Docker VM and the test database's connections, with
  the per-unit cost taken from the measured peaks; env vars pin it. Lanes,
  `package_repeat`, `product_repeat`, `boundary.packages` and sobelow all
  take units from it, admitted only while live free memory has room. The
  budget and its reason print in one line at run start.
- Every `mix test` lane passes `--max-cases`; the lanes' cases add up to the
  budget's.
- `product_repeat` compiles a directory once.
- Lagrange's package lanes seed a missing dependency build from a sibling
  package's build when no package config configures that dependency.
- An own test database server gets a 1.5 GB tmpfs and 128 MB of shm; the
  machine-global lane splits into at most two partitions.
- `SourceRules.files/2` and `Registries.Source.files/2` list a recursive
  glob through git, so a walk never enters an ignored tree or follows a
  symlink; the source cache removes the scan files of rule modules that
  changed.
- WiringTest, MaintainTest and the old-names test build their trees under
  the system temp directory and remove them.
- The pacing table drops a seen hostname untouched for longer than a
  certificate lives; model-access grants expire.
- Child VMs of the gate and lane runners start with scheduler busy-wait
  off, and dependency compiles split over the budget's units
  (`MIX_OS_DEPS_COMPILE_PARTITION_COUNT`, supported by Elixir 1.20.4).
- A linked worktree's package lanes seed a missing dependency build from
  the main checkout by copy-on-write clone, never a symlinked `_build`.
- The compile-connected ceiling (`platform/FR-064`) is re-measured over the
  current paths, and the cheap chains (the test kit's and the registries'
  module attributes) are broken.
- Guards: a source rule against root-wide tree walks in gate and rule code;
  a test-hygiene row against new links in tests; the lane run fails
  when it leaves new files or a symlink back into the checkout; every rule
  and step runs under a heap cap; precommit reports each step's peak memory
  and fails on a jump over a stored baseline; the lane runner samples each
  child's RSS and kills one over a cap, naming the lane.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the budget, the child VM env, the worktree dependency seed, the lane case counts, the repeat runs, the lane
  watchdog, the run hygiene check, the test database server size and the
  fixtures outside the repo.
- `verification`: the git-listed source scans, the cache garbage, the walk
  rule, the heap cap and the memory baseline.
- `hosting-routing`: the seen-hostname sweep.
- `model-access`: grant expiry.

## Impact

`packages/gatehouse` (budget, lanes, watch, repeat, suite checks, gates,
memory, capped runs, source rules, source cache, registries),
`packages/lagrange_test_kit` (database, the idle-db wiring),
`packages/lagrange_gen` (test hygiene),
`packages/lagrange_hosting` (pacing), `packages/lagrange_model_access`
(grants), Lagrange `ops/` (lanes, gates, runs, source rules) and three test
files.

## Non-Goals

- axonn's own gate wiring (fix lanes C, G and I of the report).
- A machine-level watchdog (launchd or systemd); the watchdog lives in the
  lane runner.
- Changing which tests run or what a step checks.

## Consumers

- axonn: `ops/lib/lanes.ex` runs its lanes through `Gatehouse.Tests.Lanes`.
- Reelsberry: its gate runs the same lane runner after its next pin bump.

Cost: one budget module and a sampled child per lane. Escape hatch: the
`*_TEST_LANES`, `*_TEST_CASES` and `*_MEM_RESERVE` env vars pin the budget.
