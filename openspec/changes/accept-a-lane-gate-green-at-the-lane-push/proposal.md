## Why

`mix gatehouse.lane.push` pushes only when a local `precommit` verdict
is recorded for HEAD's tree (`coding-loop/FR-495`;
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:71-85`).
A lane on the loop host proves its tree on the check host instead, with
`ssh gate@178... lagrange-lane-gate REPO precommit < BUNDLE`, as the
lane rules ask on a CPU-saturated host. That run writes no row on either
host: `lagrange-lane-gate` prints `lane-gate: run ID of REPO, gate G,
tree T, exit N`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:424`)
and never calls `lagrange-verdict`, and `Gatehouse.HeavyRun.Remote`
records a host pass only for `prepush`
(`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:267`).
So a lane that is green on 178 is refused at its push. On 2026-11-26
lanes seathealth-1126 and msgcheck-1126 were refused with "no precommit
verdict is recorded for HEAD's tree" though 178 was green on their trees.
One was pushed by hand and one stayed unpushed (design.md, `## Evidence`).

## What Changes

The approved change `publish-gate-verdicts-on-the-mirror` (`gates/FR-092`,
`gates/FR-093`) already makes a gate host publish each verdict row to the
mirror and makes `mix gatehouse.lane.push` read published rows through
`Gatehouse.Verdicts.fetch/3`. That covers a lane that ran the gate by
`ssh` and a seat the lane never asked. This draft drops its own
`coding-loop/FR-969` (a seat ask through `lagrange-lane-gate REPO status
--tree T`) because `gates/FR-093` states the same push on a gate host's
green. What stays:

- **`coding-loop/FR-968`:** a routed precommit (`Gatehouse.HeavyRun.Remote`,
  attached) whose seat's end line names exit 0 and the tree of the clean
  HEAD it sent records a local `precommit` verdict `ok` for that tree,
  with `seat: NAME` and the run id, the way a routed prepush records its
  pass today. It needs no mirror: it is the local row `gates/FR-093` reads
  first, and the push still works when the mirror is unreachable
  (`gates/FR-093/S3` refuses there).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-968` extends the lane push
  of `push-a-lane-by-one-gated-command` to a routed check host green.

## Non-Goals

- One verdict store shared by every host, a seat ask at the push and the
  push of a lane gate run made by `ssh`: the approved
  `publish-gate-verdicts-on-the-mirror` (`gates/FR-092`, `gates/FR-093`).
- Sharing a pass between worktrees of one host: `testing/FR-1411` of the
  draft `catch-landing-failures`.
- The remote name: `lane.push` still pushes to `server`.

## Impact

- `packages/gatehouse`: `Gatehouse.HeavyRun.Remote` records a precommit pass.
