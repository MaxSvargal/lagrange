## Why

Lanes keep spending turns to prove that a failure is not theirs.
MEASURED 2026-11-13 (orchestrator, lane hand-backs): 5 hand-backs that day
carried a `package_repeat` failure in a test file the lane's diff did not
touch, and each lane spent turns re-running the test on the base by hand
to show it was a base flake before handing back. The same day's host
prepushes were 30% green (29 of 98), and each red costs 25 to 90 minutes
of host time (`derive-gate-records-on-the-proven-tree`, Why).

The seed repeat (`testing/FR-009/S3`) runs every changed package's whole
suite under several seeds, so it reaches test files the diff never named.
When one of them fails, nothing asks whether it fails at the base too:

- the step fails, and the hand-back's verdict with it;
- the flake ledger (`testing/FR-1083`) writes a `seed_repeat` event, but a
  landing forgives only a test with a flake event dated before the lane's
  first commit (`testing/FR-1085/S3`), which a first-seen base flake has
  not;
- the lane protocol tells the agent that a finding failing on the base is
  not its own, but leaves the proof to the agent.

## What Changes

- **A repeat failure in an untouched file is rerun on the base**
  (`testing/FR-1250`). When `package_repeat` fails a test in a file the
  diff does not touch, the step reruns that file at the base sha with the
  failing seed, three times by default, within a deadline. A failure
  there attributes the failure to the base; three passes keep it the
  lane's, and the finding says so with the seed and the base sha.
- **A base failure is a flake finding, not a red hand-back**
  (`testing/FR-1251`). The step records a `flake` event of source
  `base_rerun` with the seed and the base sha, opens a flake item (a
  warnings register row with an owner and an end date,
  `testing/FR-1085`), and passes the step for that test. The hand-back
  lists it under base findings. A failure in a file the diff touches is
  never rerun and always fails.
- Gate freeze: no new gate step. `package_repeat` gains a rerun phase for
  the failures it already found.

## Non-Goals

- Fixing any flaky test. A flake item names it for the hardening share.
- Rerunning failures of `product_repeat`, the suites or any other step.
  The same rule may follow there once this one is measured.
- Quarantining. `testing/FR-1084` and `testing/FR-1085` own quarantines;
  this change only produces the earlier flake event they read.
- Retrying a failure on the lane's own tree. A retry would hide a lane
  defect; the rerun is on the base only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1250` and `testing/FR-1251`.

## Impact

- `gatehouse`: `Gatehouse.Tests.Repeat` (the rerun phase),
  `Gatehouse.Tests.Flake` (the `base_rerun` source),
  `Gatehouse.Tests.FlakeRate` (`--register` from the step),
  `Gatehouse.Base` (the base sha and its worktree), `mix
  gatehouse.handback` (the base findings section).
- `gatehouse_openspec`: the lane protocol skill's line on base findings
  points at the step's output instead of a hand proof.

## Metric

- Hand-backs that carry a hand-made base proof for a `package_repeat`
  failure: 5 on 2026-11-13; target 0 in the first week after landing.
- Red hand-back verdicts whose only failure is a `package_repeat` test in
  an untouched file that fails at the base: target 0.
- Added wall time of `package_repeat` on a green run: target 0 (the rerun
  starts only after a failure).

## Assumptions

- A base worktree at the base sha can be made from the parked builds of
  `prepare-a-worktree-once-per-lock` when the lock matches, else from a
  fresh clone of the lane's build.
- "Untouched" means the file is not in the diff's changed paths
  (`Gatehouse.Base.changes/2`); a test file whose subject the diff
  changes is rerun too, and a base failure there is still the base's.
- `keep-one-flake-ledger-and-owned-quarantines` lands first: it defines
  the `flake` event, the warnings register rows and the landing's
  forgiveness rule.

## Consumers

- `packages/gatehouse/lib/gatehouse/tests/repeat.ex`, every
  `package_repeat` run in a lane, a hand-back and the loop host's
  prepush.
  Cost: on a failure in an untouched file, three seeded runs of that one
  file at the base, bounded by `GATEHOUSE_BASE_RERUN_DEADLINE` (default
  10 minutes).
  Escape hatch: `GATEHOUSE_BASE_RERUN=0` keeps today's behaviour.
- Lane agents and the orchestrator: a base flake arrives as a finding with
  its seed instead of a red verdict to argue with.
  Cost: none.
