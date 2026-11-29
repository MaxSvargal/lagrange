## Why

Lanes reach the queue with reds the cheap train steps catch. On the night of 2026-11-29: `api.snapshot` (lgagenttools), sobelow BinToTerm (lgcodeindex, train193) and `coder_prompt_test` (lgtaskpack, train188). The lanes had run only `step:affected` on 178. Each red cost a train, a bisect and a fix lane (`~/orch/trainq/events.log:3037` is the lgtaskpack fix).

The lane gate offers `precommit`, `prepush`, `step:NAME`, `precommit-step:NAME` and `files:` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:177`), and the cheap list of `openspec.check` sits in the prepush list only (`ops/lib/gates.ex:200`). Approved `hold-a-lanes-push-on-the-cheap-checks-of-its-merge` holds a push on the checks of its merge; it does not give the queue a record to refuse on, and does not cover sobelow, package_surface or the api snapshot.

## What Changes

- **`coding-loop/FR-1889`: a `lane-ready` gate runs the train's cheap and source steps on the lane tip, and the queue refuses an entry without its green record.** The gate on 178 runs `affected`, `sobelow`, `package_surface`, the api snapshot and `openspec.check` on the lane tip, and records one row keyed by the tip's tree. The queue refuses to add an entry whose tip has no green `lane-ready` row.

## Non-Goals

- Test suites beyond `affected`: the train still proves them.
- Approving or landing: the gate only records.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1889`.

## Metric

- `lane_reds_found_by_a_train`: reds of the cheap and source steps found on a train for a lane. Night of 2026-11-29: 3 (api.snapshot, sobelow, coder_prompt_test). Target 0.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (gate name and record), `ops/lib/gates.ex` (the step list), `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` (the refusal), tests in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_ready_test.exs`.

## Consumers

- The lane gate on 178: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` gains the gate name `lane-ready`.
- The land queue: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` reads the record when an entry is added.

Cost: about 1 task over two packages, one 178 run of the cheap tier per lane tip.
Escape hatch: `land: [require_lane_ready: false]` adds entries without the record, as today.
