## Why

`mix openspec.check` fails on `main` since `d14563d075` (see `## Evidence`): at `openspec/specs/testing/spec.md:422` the scenario `testing/FR-001/S5` names `ops/lib/tier_lanes.ex`, which `1c13ff969f` removed on 2026-11-09 when the lane table moved into the test kit. The delta of `speed-up-the-dev-loop` was written before that move and was archived after it, so the archive brought the old path into the living spec. Every push that runs the check is refused until the path is corrected.

## What Changes

- **The live lane table** (`testing/FR-001/S5`). The scenario names `packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex` in place of the removed file. The code and its test already select every test file on that path.
- `select-tests-by-the-functions-they-reach`, which modifies the same requirement, gets the same path in its delta, so its archive does not bring the old one back.

## Non-Goals

- Any change of behaviour: `.gatehouse.exs` already lists the live files.
- A check of an open change's delta for removed paths.

## Metric

`stale_spec_refs`, the findings of the `spec refs` check on `main`: 1 before, 0 after.

## Capabilities

### Modified Capabilities

- `testing`: the lane table scenario names the live file.

## Impact

- `openspec/specs/testing/spec.md`: one path.

## Evidence

- MEASURED 2026-12-31 on `4575a0d29b`: `mix openspec.check` ends with 1 failed step, `openspec/specs/testing/spec.md:422: spec refs: ops/lib/tier_lanes.ex names nothing in the tree`.
- `packages/gatehouse/test/gatehouse/tests/closure_triggers_test.exs:65`: the test of S5 already reads the live paths.

## Consumers

None: no package, setting or command changes.
