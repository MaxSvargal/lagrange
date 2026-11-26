## Why

A lane that continues another lane's work cannot take over its claim.
`coding-loop/FR-515` (change `fix-seven-loop-and-lane-gaps-found-on-1116`,
`openspec/changes/fix-seven-loop-and-lane-gaps-found-on-1116/specs/coding-loop/spec.md:72`)
makes `task_commit` take a change's claim for the checked-out branch and
refuse when another holds it. On 2026-11-25 lane `lane/gapfix2-1125`, cut from
the tip of `lane/gapfix-1125`, was refused for every task of
`fix-seven-loop-and-lane-gaps-found-on-1116` because `refs/claims/` for that change was held
by `lane/gapfix-1125`, a lane claim, which counts by the claim rule
(`packages/lagrange_loop/lib/lagrange/loop/claims.ex:55`, `held/4`: a holder
that is not the claimant and not lapsed is `{:taken, holder}`). The successor
had the holder's commits in its history and the holder had stopped; the only
ways through were to release by hand or to hand-commit without the claim,
which the lane did. The `## Evidence` section of the design lists what was
read. The orchestrator chose option (b): a claim holder's descendant branch
inherits the claim.

## What Changes

- **A descendant inherits the claim** (`coding-loop/FR-940`). When a take
  of a claim (`claim`, `claim --branch`, `task_commit`) finds it held by a
  branch holder `H`, the claimant takes it over, under the lease of
  `coding-loop/FR-241`, if the claimant's `HEAD` contains the tip of `H` on the
  mirror and no commit of `H` is missing from it. The new claim names the
  claimant and records the old holder as `from`. The take prints
  `claim inherited from H`.
- **The cases that must refuse** (`coding-loop/FR-941`): a fork that lacks
  commits of the holder's tip (the holder is still working), a holder that is
  a loop (`loop:`) or a freeze (`freeze/`), a holder branch the mirror does
  not hold, two descendants taking in the same moment, and a remote that does
  not answer.

## Non-Goals

- Changing when a claim lapses (`coding-loop/FR-344`, `coding-loop/FR-611`).
- A handover between unrelated branches; that stays `release` by the holder or
  `release --force` by a person.
- Draft changes, which take no claim (`coding-loop/FR-515`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-940` and `coding-loop/FR-941`.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Claims` (the take). `packages/gatehouse_openspec`:
`Gatehouse.OpenSpec.IdClaims` (the lease replace carries `from`) and the task
commit that FR-515 adds. `docs/agents/` names the rule.

## Consumers

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`: a successor
  lane's `task_commit` stops refusing on its predecessor's claim.
  - Cost: one `git merge-base --is-ancestor` and one `ls-remote` of the holder's
    branch per refused take, no cost when the claim is free or held by the branch.
  - Escape hatch: `release --force CHANGE` by a person, as today.
- RESHER (`packages/lagrange_loop` through its `mix.exs` pin): the orchestrator
  stops re-pointing a claim per successor lane.
  - Cost: none beyond the above.
  - Escape hatch: the same.
