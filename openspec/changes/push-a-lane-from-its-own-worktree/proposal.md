## Why

The owner, 2026-12-06 (translated): "all of the orchestrator's routine goes into the platform or into the steward". A lane ends with `mix gatehouse.lane.push` (`coding-loop/FR-495`), which checks the lane's branch, clean tree and green verdict and pushes `lane/NAME` to `server`. On a loop host, `mix` is the shim that runs every command on a check host's seat (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:1`, `deployment/FR-1676`). The seat checks out the sent work tree detached, so `Gatehouse.OpenSpec.LanePush` reads no branch there (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:36`) and refuses every lane. The shim already runs `mix lagrange.loop` here, as a local VM on a build the seat compiled (`lagrange-mix:46`); `lane.push` is not on that path.

## Evidence

- Measured by the orchestrator on 2026-12-06: for every lane, `mix gatehouse.lane.push` through the shim answered that the seat's detached checkout "is not a lane branch; nothing pushed". The orchestrator then bundled the lane, ran the land gate, checked `HEAD^{tree}` against the gate's tree and the fast-forward, and pushed by hand.

## What Changes

- **`gatehouse.lane.push` runs in the caller's worktree (`deployment/FR-2203`).** The shim runs `mix gatehouse.lane.push` here, as it runs `mix lagrange.loop`: on the build the seat compiled for the same tree and env, in the caller's work tree, so the command reads the caller's branch, status, verdict record and `server` remote and pushes from there. Nothing of the command runs on a seat but the compile.

The landing after the push (the land gate on the lane's tree, the tree and fast-forward checks, the push of `main`) is `land-a-green-lane-without-the-orchestrator` (`coding-loop/FR-682` to `FR-684`), which gets this evidence.

## Non-Goals

- Running other gatehouse commands here.
- Changing what `lane.push` checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2203`.

## Metric

- Lanes pushed by hand by the orchestrator: every lane on 2026-12-06. Target 0.

## Impact

- `lagrange_host`: the `lagrange-mix` shim of the `loop_host` role and its tests.
