## Why

A lane's one commit is its gate (`testing/FR-1344`): the `pre-commit` hook
(`packages/gatehouse/priv/githooks/pre-commit:152`) runs the `precommit` steps on the staged tree and refuses a red verdict
(`## Evidence`). The static steps (`source_rules`, `dsl_rules`, `package_surface`, `dead_paths`) read
the whole tree, so a finding that is already red on the lane's base, in a file the lane's diff does not touch, refuses
the lane's commit. The lane can neither cause nor fix it in scope, and nothing is committed.

## Evidence

- 2026-12-05, lane lgloopflow-1205: both of its changes were written, and the commit gate refused on four static reds
  of main 834b422f2c in files the lane did not touch. The lane committed nothing and lost its whole run; its work was
  carried over by hand into lgloopflow2-1205 after lgsync3-1205 repaired main.
- 2026-12-05, lane lgqueue-1205: four `mix precommit` runs spent on reds of its base before the lane handed back.
- `attribute-repeat-failures-to-the-base` (`testing/FR-1250`) reruns a test failure at the base inside the
  `package_repeat` step; it covers tests, not the static steps. `rerun-a-red-outside-the-diff-on-a-clean-build`
  (`coding-loop/FR-627` to `FR-630`) judges a loop turn's red in the runner, not a lane's commit.
  `report-a-base-advisory-as-a-base-finding` (`testing/FR-1402`) covers `deps.audit` only.

## What Changes

- **`gates/FR-1586`: a static finding the base already has does not refuse the commit.** For each red static step of a
  commit gate, every finding located in a file the diff from the merge base does not touch is checked against the same
  step on the merge base's tree, read from the verdict record's step key on that tree or run once there. A finding the
  base has too is reported as a base finding (a `base finding:` line, a `base-finding` note in the lane report and the
  step's row) and does not refuse the commit. A finding the base does not have, a finding in a touched file and a
  finding with no file still refuse it. A base that cannot be graded leaves every finding the lane's.

## Non-Goals

- Fixing a red base; the red main item and the repair lane stay the way it is heard of and fixed.
- Test steps: `testing/FR-1250` keeps attributing test failures to the base.
- A `mix prepush` or a landing check: they keep refusing every red, so a base red still blocks main.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-1586`.

## Impact

- `packages/gatehouse`: the commit gate's verdict (the hook path of `testing/FR-1344`), the static steps' findings
  with their file, and the lane report's `base-finding` note.
- No resource changes.

## Consumers

- Every lane and loop task that commits through `mix gatehouse.openspec.task_commit` or the hook: a base red outside its
  diff no longer refuses its commit.
  - Cost: one run of each red static step on the merge base, once per base tree; cached afterwards.
  - Escape hatch: none needed; a base red still shows on every commit as a base finding.

## Metric

- Lane commits refused only on findings the base has: 2 lanes on 2026-12-05 (lgloopflow-1205, lgqueue-1205). Target 0,
  counted from the verdict record's red rows whose every finding is a base finding.
