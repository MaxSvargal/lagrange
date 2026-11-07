## Why

The first server `prepush` on `dev1` (Ubuntu, 16 cpu, PostgreSQL 18) took
several 25-minute rounds to go green on 2026-11-07, while the Mac was green
throughout. `run-every-gate-in-one-reference-environment` removes the causes
that came from the machine. These causes came from how a failure is
reported, and remain after it:

- **`affected` stops at the first failing lane, so each round showed one
  failure and hid the rest.** `testing/FR-1073` stops new lanes once one has
  failed; `GATEHOUSE_KEEP_GOING=1` starts them all, but it is off by default
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:268`) and nothing sets it
  for a loop or for the server. One migration's
  unregistered `@contraction` was fixed in one round; two more failed the
  next run, and the next.
- **Races showed only on a 16-cpu box with a slower database.** `Port.info`
  returned `nil` on a fast exit; `OrganizationCreationTest` failed with seed
  458601; `SignInMethodsTest` flaked once. The seed-repeat check
  (`packages/gatehouse/lib/gatehouse/tests/repeat.ex:24`) varies the seed and
  nothing else, so
  a suite that is steady on 8 schedulers and racy on 16 passes it.
- **Fixes went file by file.** The loop's repair prompt carries the
  findings of the steps that failed
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:70`); when the gate
  stopped after one lane, that was one finding, and the repair that fixed it
  spent one of the lane's repairs
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:933`).
- **No one place held what a failing run knew.** A person read the seed from
  a log, the cpu count from the machine, the database settings from the
  container. The next reader had to ask.

## What Changes

- **A loop or reference run keeps going** (`gates/FR-019`). When
  `GATEHOUSE_LOOP=1` or `GATEHOUSE_REFERENCE=1` is set, a failed lane stops no
  other lane and no step whose prerequisite passed. Fail-fast stays the
  default of a person's local run; `GATEHOUSE_KEEP_GOING=0` forces it.
- **One failure report per run** (`gates/FR-020`). Every gate run writes
  `tmp/gatehouse/failures.json` and keeps the last twenty, with each failing
  test's key, file, seed and class, each lane not run, the machine (cpus,
  schedulers, operating system) and the database settings. A green run writes
  one with no failures. `--json` names the path.
- **The seed-repeat varies the scheduler count and the case count**
  (`gates/FR-021`). On a reference or nightly run its runs alternate between
  a small configuration and the machine's full one, and a failure names the
  configuration that produced it.
- **A flake is a class with evidence and an owner** (`gates/FR-022`). A
  failure that passes on its rerun with the same seed is `flake` in the
  report, with the reruns and seeds, and the report names the owner the
  quarantine of `testing/FR-1084` needs, or says there is none.
- **The loop repairs from the whole report** (`coding-loop/FR-220`). Its
  repair prompt carries every failure of the report, and a round after which
  the set of failing tests has strictly shrunk does not spend a repair.

## Already Covered, Not Repeated

- `speed-up-the-dev-loop` owns the stop after the first failed lane
  (`testing/FR-1073`) and its `GATEHOUSE_KEEP_GOING=1` escape. This change
  narrows it for loops and the reference host, with a requirement of its own:
  `FR-1073` is not in the main specification yet, so a MODIFIED delta cannot
  target it.
- `spend-fewer-heavy-runs` (`testing/FR-1006`) reruns a failed file alone and
  calls it `passes alone` or `fails alone`, never `flaky`. The class here is
  the report's field `flake`; the printed words stay as `FR-1006` has them.
- `keep-one-flake-ledger-and-owned-quarantines` (`testing/FR-1083` to
  `FR-1085`) records a flake as one event, requires an open owner for a
  quarantine, and lets a landing quarantine a flake its change owns. This
  change adds only where the report gets the owner from and what the loop does
  when there is none; it writes no second event and no second ledger.
- `name-the-load-flakes-and-fix-them-at-their-causes`
  (`testing/FR-1047`, `mix gatehouse.flake`) reproduces a flake under load on
  demand. `gates/FR-021` is the scheduled form on a reference run.
- `testing/FR-079` (the repeat check reruns a differing test alone with its
  seed and tells load from order) stays as it is; `gates/FR-021` adds the
  variant to the runs it compares.
- `run-every-gate-in-one-reference-environment` owns the reference marker and
  the nightly run (`gates/FR-017`, `FR-018`); this change makes keep-going and
  the varied repeat the content of that run.
- `learn-agent-practices-from-run-metrics` and `learn-from-each-incident`
  own agent waste and the lesson journal. Nothing here touches them; the
  report is an input the journal can read.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-019` to `gates/FR-022`. `gates` is created by
  `split-the-testing-capability`; ids were allocated 2026-11-07 above the
  highest id any local branch holds.
- `coding-loop`: adds `coding-loop/FR-220`.

## Non-Goals

- Making a person's local run keep going. A person with one failing file wants
  it first; fail-fast stays the local default.
- A second flake ledger or a second quarantine path (`testing/FR-1083` to
  `FR-1085` own both). The report only names evidence and an owner.
- Writing the quarantine tag. A gate step is a check and never changes a
  tracked file; the report prints the tag a person or a lane adds.
- Simulating a slower database. The reference machine supplies one; the
  report records its settings so a failure can be read against them.
- Retrying a failed lane until it passes. A retry hides the class; the report
  records the first failure and its reruns.

## Assumptions

- `testing/FR-1073`, `FR-1083` to `FR-1085` and `FR-1006` are not on
  `lane/land-2`; their text was read from the drafts that carry them, and
  tasks that edit their code wait for those to land.
- `run-every-gate-in-one-reference-environment` lands first or together; the
  reference marker, `GATEHOUSE_REFERENCE`, is its.
- `Lagrange.Loop.Gate.parse/2` ignores `--json` lines that hold no step
  `name` and `status`, so the report's path line does not disturb an older
  reader (read 2026-11-07 in `gate.ex`).

## Impact

- `packages/gatehouse`: `Gatehouse.FailureReport` (new), the lane runner's
  stop rule (`Gatehouse.Tests.Lanes`), `Gatehouse.Tests.Repeat`, `--json`.
- `packages/lagrange_test_kit`: `LagrangeTestKit.Database.describe/1`, the
  database settings the report reads.
- `packages/lagrange_loop`: `Lagrange.Loop.Gate`, the repair prompt and the
  repair count in `Lagrange.Loop.Runner`.
- `ops`: the reference and nightly runs use keep-going and the variants.
- `docs/agents/gates.md` and `docs/agents/testing-runs.md`: one paragraph each.

## Metric

- Rounds to green: gate runs between the first red and the next green on one
  worktree, read from the kept reports. 2026-11-07 on `dev1`: several, reported
  by the person who ran them, not measured. Target: at most two for a failure
  with several causes, because the first round shows all of them.
- Repairs spent per lane: not measured yet (task 6.1 reads the loop's repair
  events). Target: falls when a repair that shrinks the failing set is free.
