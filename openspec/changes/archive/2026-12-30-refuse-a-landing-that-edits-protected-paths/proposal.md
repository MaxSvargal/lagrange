## Why

An approval cut `land-every-lane-through-one-queue` down to the queue that works, and two gaps it had named stayed open. The operator asked for one change for both on 2026-12-30: "Yes. And then merge to main." (to "draft the new change for the two gaps").

**No landing route refuses an agent's edit of a protected path.** The commit hook runs `readonly` and `test_integrity` and refuses an agent's finding, but a commit made without the hook meets nothing that refuses it later:

- `mix lagrange.ship` runs neither guard: its steps end at compile, the migration chain, the Ash sections and the static checks (`ops/lib/ship.ex:151`).
- `mix gatehouse.hotfix.land` runs both over the whole range (`landing/FR-010`, `packages/gatehouse/lib/gatehouse/hotfix_land.ex:418`), but as the caller. A guard blocks only an agent; for anyone else it prints the finding and ends as a warning, which does not block (`packages/gatehouse/lib/gatehouse/actor.ex:77`). The orchestrator and the steward land the lanes, so an agent's edit lands with a warning.

**The shipped skills name a command a product does not have.** `mix lagrange.ship` lives in the platform's own `ops/` (`ops/lib/mix/tasks/lagrange.ship.ex:1`), and so does `mix lagrange.land`. The skills go to every product and send its orchestrator there first (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:106`), where the command is not found. `mix gatehouse.hotfix.land BRANCH...` lands the same batch in both.

## What Changes

- **`landing/FR-012`**: both landing commands judge the range they push by the two guards as an agent's work. A person's commit passes as it does today.
- **`landing/FR-013`**: a shipped skill names a landing command every product has; the platform's own command stands only beside it.
- **`coding-loop/FR-256`**: the two guards join the checks before a push.

## Non-Goals

- A new check or a new gate step: both guards exist, and a lane's commit already meets them.
- Any other precommit step before a landing: compile stays the only heavy one.
- The guards themselves, and what counts as a person's commit (`verification/FR-9121`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: ADDED `landing/FR-012` and `landing/FR-013`; MODIFIED `coding-loop/FR-256`, which that spec holds.

## Impact

- `gatehouse`, `packages/gatehouse/lib/gatehouse/hotfix_land.ex`: the actor of the guards step.
- `ops`, `ops/lib/ship.ex`: the guards after compile.
- `gatehouse_openspec`, `packages/gatehouse_openspec/priv/claude_plugin/skills/`: the landing lines of the orchestrator and reviewer skills.

## Consumers

- Whoever lands lanes in the platform or a product: an orchestrator, the steward, a person.
  Cost: the two guards once per landing, and a lane whose reviewed test change is not a person's commit stays out until it is.
  Escape hatch: the person commits the edit (`mix gatehouse.instruct`), and the landing passes.

## Evidence

- MEASURED 2026-12-30 at `12fffebb9a`: `mix gatehouse.step readonly,test_integrity` as `agent` over the last 20 first-parent landings of `main` found nothing, so the stricter reading would have refused none of them.
- The skills name `mix lagrange.ship` or `mix lagrange.land` in 15 lines of 9 files, 13 of them without the command a product has.

## Metric

| Item | Baseline (2026-12-30) | Target |
|---|---|---|
| Landing commands whose guards do not block an agent's edit | 2 of 2 | 0 |
| Lines of the shipped skills that name only a platform command | 13 | 0 |
