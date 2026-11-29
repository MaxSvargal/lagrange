## Why

On 2026-11-19 two open changes on main declared the same requirement id,
and every lane's commit gate went red on the whole-tree step
`openspec.ids.check` (`ops/lib/gates.ex:295`), though none of those lanes
had touched either change. Observed by the orchestrator, not a timed
measurement.

Two gaps let it happen and let it spread:

- The reservation guard `Gatehouse.OpenSpec.UnreservedIds`
  (`verification/FR-1160`) blocks only an agent, skips a commit on the
  base branch, and is advisory for a person or a clone with no remote
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/unreserved_ids.ex:1-13`).
  An id written by hand on main is never checked against the claims.
- `Gatehouse.OpenSpec.Ids.collisions/1` reads the whole tree, so a
  collision already on the base fails every later commit, not the commit
  that made it. The hand-back renumbers only the lane's own drafts.

## What Changes

- **A collision outside the diff is a base note
  (`verification/FR-1363`).** At the commit gate and at the hand-back,
  `openspec.ids.check` reports a collision none of whose claimants the
  diff against the base touches as a base note naming both changes, and
  does not fail. A collision with a claimant the diff touches fails as
  today. The landing run on the base keeps the whole-tree check strict.
- **Unreserved ids are refused for every actor (`verification/FR-1364`).**
  When the id remote answers, an id the commit adds and nobody reserved is
  a blocking finding for a person and on the base branch too, with the
  same fix (`mix gatehouse.openspec.id_next --claim ID`). With no remote,
  or one that does not answer, it stays advisory.

## Non-Goals

- Renumbering the colliding changes; the base note names them, and the
  hand-back or a person renumbers.
- Changing where claims live; see Open Questions in the design.
- Loosening the landing check: a collision still cannot land.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1363` and `verification/FR-1364`
  (added).

## Metric

- Lanes whose commit gate failed on a collision they did not make, per
  day: every lane on 2026-11-19 until the collision was renumbered
  (observed). Target 0.
- Collisions that reach the base branch: no baseline; target 0.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Ids` (scope by diff),
  `Gatehouse.OpenSpec.UnreservedIds` (every actor, the base branch).
- `ops`: the `openspec.ids.check` step's mode in `ops/lib/gates.ex`.
