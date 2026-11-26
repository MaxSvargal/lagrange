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

- **`coding-loop/FR-968`:** a routed precommit (`Gatehouse.HeavyRun.Remote`,
  attached) whose seat's end line names exit 0 and the tree of the clean
  HEAD it sent records a local `precommit` verdict `ok` for that tree,
  with `seat: NAME` and the run id, the way a routed prepush records its
  pass today.
- **`coding-loop/FR-969`:** `mix gatehouse.lane.push` with no local verdict
  for HEAD's tree asks each check host seat of the repository for the
  end of its last precommit run of that tree, through a new
  `lagrange-lane-gate REPO status --tree T` (today `status` takes a run id). It pushes on an `exit 0` of the same
  tree and names the seat and run in the hand-back block. Any other
  answer, or no seat, refuses as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-968` and `coding-loop/FR-969` extend the lane push
  of `push-a-lane-by-one-gated-command` to a check host's green.

## Non-Goals

- One verdict store shared by every host (lane archdrafts-1126 drafts it).
  This change reads only the run the lane itself sent, or the seat's own
  record of that run.
- Sharing a pass between worktrees of one host: `testing/FR-1411` of the
  draft `catch-landing-failures`.
- The remote name: `lane.push` still pushes to `server`.

## Impact

- `packages/gatehouse`: `Gatehouse.HeavyRun.Remote` records a precommit pass.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.LanePush` asks a seat.
- `packages/lagrange_host`: `lagrange-lane-gate status --tree T` answers the
  last run of tree T in the status line form of `lagrange-lane-gate:57`.
