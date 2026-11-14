## Context

See proposal.md, Why. MEASURED 2026-11-13: 5 hand-backs proved by hand
that a `package_repeat` failure in an untouched file was a base flake.
Record: `docs/agents/measurements.md`, "From the host prepush verdicts".

The step already knows the failing test, its file and the seed
(`testing/FR-009/S3`). What it lacks is the question a lane answers by
hand: does the same test fail at the base?

## Decisions

### D1. Which failures are rerun

After the seeded runs, the step splits the failed tests by file. A file
in the diff's changed paths (`Gatehouse.Base.changes/2`, the same list
the repeat picks packages from, as SCR-003 of
`name-the-load-flakes-and-fix-them-at-their-causes` fixed it) is the
lane's and is not rerun. Every other file is rerun.

### D2. How the base rerun runs

- The base is `Gatehouse.Base.ref/1` resolved to a sha, the fork point
  the verdict mirror judges.
- The worktree is a detached checkout of that sha, from a parked build
  when the lock matches (`prepare-a-worktree-once-per-lock`), else a
  copy-on-write clone of the lane's `_build` and `deps`.
- The run is `mix test FILE --seed SEED` in the failing package's
  directory, three times by default (`GATEHOUSE_BASE_RERUN_RUNS`), each
  holding a unit of the shared pool (`testing/FR-903`).
- The whole rerun is bounded by `GATEHOUSE_BASE_RERUN_DEADLINE` (default
  10 minutes) with the deadline mechanics of SCR-003 (the seed's process
  tree is killed and named).

### D3. The verdict

| Base reruns | Attribution | Step |
|---|---|---|
| at least one fails the same test | base | passes for that test |
| all pass | lane | fails, naming the seed, the base sha and "passed 3 of 3 at the base" |
| deadline or setup failure | lane | fails, naming why the base could not answer |

An unanswered base keeps the failure the lane's: the rerun only ever
removes a red it can prove is not the lane's.

### D4. What a base flake records

- A `flake` event (`testing/FR-1083`) of source `base_rerun`, keyed by the
  test key, with the seed, the base sha, the runs and the failed runs.
  This event is dated before any later lane's first commit, so a later
  landing that fails the same test quarantines it under
  `testing/FR-1085/S3` instead of refusing.
- A flake item: the warnings register row `mix gatehouse.flake.rate
  --register` writes (`testing/FR-1085/S2`), owned by the capability
  owner of the test's package (`give-each-capability-an-owner`), else
  `hardening`, ending 14 days out. One row per test key; a second base
  flake of the same test adds an event and keeps the row.
- A line in the step's output and in the hand-back's base findings,
  naming the test, the seed, the base sha and the register row.

## Reuse record

- `Gatehouse.Tests.Repeat` and `Gatehouse.Tests.SuiteChecks.seeded_runs/3`
  with its `:deadline` (SCR-003 of
  `name-the-load-flakes-and-fix-them-at-their-causes`).
- `Gatehouse.Base.ref/1` and `Gatehouse.Base.changes/2` for the base and
  the touched paths.
- `Gatehouse.Tests.Flake.record/3` for the event, a new source only.
- `mix gatehouse.flake.rate --register` for the register row.
- `Gatehouse.Tests.Lanes.with_slot/4` for the pool unit.
- The parked builds of `prepare-a-worktree-once-per-lock` for the base
  worktree.

Enforcement: `Gatehouse.Tests.Repeat` computes the step's outcome from
D3; nothing outside the step can pass a failed test.

## Risks

- A lane defect that also breaks the base by coincidence (the same test
  fails at the base for an unrelated reason) is hidden for that test. The
  flake item names it, and the lane's other tests still grade it.
- A base rerun adds up to the deadline to a red run. It runs only on a
  failure, so a green run pays nothing.
- A flake that shows once in many seeds may pass three base reruns and
  stay the lane's. That is today's outcome, and the finding now says the
  base passed, which tells the agent where to look.

## Open Questions

- The flake item's owner when the test's package has no capability owner.
  Options: (a) `hardening`, the reserved share of
  `limit-open-changes-and-reserve-a-hardening-share`; (b) the lane's
  change. Recommendation: (a); the lane did not cause it.
- Whether `product_repeat` follows in this change. Options: (a) after the
  first week's measurement, in a follow-up; (b) now. Recommendation: (a),
  the measured cost is only for `package_repeat`.
