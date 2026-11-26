## Why

`mix openspec.check` has a 30 s budget (`gates/FR-028`, `ops/lib/gates.ex:123`). All 28 train logs of 2026-11-23 to 2026-11-25 that hold a figure are over it: 111.0 to 348.3 s, median 180.5 s; on the check host, 7 prepush runs took 31.8 to 181.5 s (design.md, Evidence). So a check that could run at every step is run once per train, and the trains that went red on it lost an hour or more (`hold-a-lanes-push-on-the-cheap-checks-of-its-merge`).

The check already skips a step whose inputs did not change (`testing/FR-1290`): a step that declares `paths:` is passed from its content key. Only `change files` and `openspec validate` do (`ops/lib/gates.ex:282`, `ops/lib/gates.ex:293`); every other step runs on every change of any file, though a lane's diff touches a few of their inputs. The six slowest steps of train33 (`openspec.status.check` 118.5 s, `scenario links` 102.5 s, `ash sync` 87.2 s, `lessons` 75.5 s, `change files` 68.8 s, `change shape` 54.9 s) are the cost, and two steps run at once (`ops/lib/mix/tasks/openspec.check.ex:22`).

## What Changes

- Each check of `Ops.Gates.list(:openspec_check)` declares `paths:` (`gates/FR-085`), the globs it reads, and a check that reads the git tree itself (`bookkeeping.attributes`, `openspec.status.check`, `spec refs`) declares them too. A run whose tree differs from a recorded pass only outside a step's `paths:` passes that step from the key. `mix openspec.check --all` still runs every step (`testing/FR-1172`).
- A step of the list without `paths:` and without a written `whole:` reason fails the table check (`gates/FR-085`), as `step_inputs:` does for the gate (`gates/FR-032`).

## Non-Goals

- The prepush's own scope: `spend-the-prepush-on-what-changed` (its task 2.5 gave two checks their `paths:`).
- Making one check faster: this change decides when a check runs. The profile of task 1.1 says which is left.

## Metric

- Seconds of `mix openspec.check` on a train's merged tree, from its log: median 180.5 over 28 trains. Target: at most 30 on a train whose diff touches no more than 10 files outside `openspec/changes/<its changes>`, and a median at most 60 in the week after landing, falsified by a higher median.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-085` added.

## Impact

- `ops/lib/gates.ex` (the `openspec_check` list), `ops/lib/mix/tasks/openspec.check.ex`, `packages/gatehouse/lib/gatehouse/table.ex`.
