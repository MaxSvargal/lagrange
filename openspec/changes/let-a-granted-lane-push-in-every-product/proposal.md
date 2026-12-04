## Why

Train mode, decided by the owner on 2026-11-16, lets a lane push its own
branch to `server lane/<name>` after a green `mix precommit` when the
brief grants it. Lane agents keep refusing the grant, because the
protocol they load is the copy installed in the product the session runs
in, and that copy still reads "Never push. ... Pushing is a person's act."
The shipped skill was fixed for Lagrange lanes
(`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:30`),
but it names only `mix gatehouse.lane.push`, which a product pinned to an
older Lagrange does not have, and nothing reinstalls a product's skills
when its pin moves: `mix lagrange.upgrade` runs `usage_rules.sync` only
(`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:517`). See
design, Evidence.

## What Changes

- **The protocol names the grant.** The lane protocol says a brief that
  grants the lane push is the person's act, and the lane then pushes once,
  after its last commit and a green `mix precommit`: with `mix
  gatehouse.lane.push` where the product has it, else with exactly
  `git -C <wt> push server HEAD:refs/heads/lane/<name>`. Every other push,
  any push to another remote, a force and a remote delete stay forbidden
  (`coding-loop/FR-518`).
- **An upgrade reinstalls the skills.** `mix lagrange.upgrade` reinstalls
  the skills recorded in `.gatehouse/skills.json` from the new pin and
  lists the files it changed in its report (`coding-loop/FR-519`).

## Non-Goals

- Upgrading any product's Lagrange pin; that stays the product's change.
- Letting a lane push without a grant in its brief, or to `origin` or
  GitHub.
- Changing `mix gatehouse.lane.push` (`coding-loop/FR-495`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-518` and `coding-loop/FR-519` (added).

## Metric

- Granted lane pushes a lane agent refused and the orchestrator made by
  hand: at least 1 on 2026-11-17 (this lane's brief had to argue the grant
  against the installed copy); target 0, falsified by a hand-back that
  reports a granted push not made (`coding-loop/FR-518/S1`).

## Impact

- gatehouse_openspec: the shipped `lagrange-lane-protocol/SKILL.md` and
  `references/handback.md`, and the skill test.
- lagrange_gen: `Mix.Tasks.Lagrange.Upgrade` runs the skills install after
  `usage_rules.sync`.
- Products: the new text reaches each one at its next `mix
  lagrange.upgrade`.
