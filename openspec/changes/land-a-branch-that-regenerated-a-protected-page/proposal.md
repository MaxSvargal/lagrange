# Land a branch that regenerated a protected page

## Why
On 2027-01-01 `mix lagrange.ship origin/lane/lgverify-1231 origin/lane/lgspeed-1231` left `main` where it was, although every seat run was green. The first branch was refused for five pages under `openspec/specs/*/contract.md` whose Ash region a generator writes: the guards judged what the branch had committed there (`packages/gatehouse/lib/gatehouse/landing.ex:103`). The second was refused by the checkout's own `pre-push` hook, which asks for a precommit pass no landing makes, while `coding-loop/FR-256` says no precommit step runs before the push. The `regenerate` merge driver was `cp %O %A`: on a page both sides changed, it also dropped both sides' text outside the region without a word.

## What Changes
- A landing puts every `merge=regenerate` file a branch changed back as `main` has it, judges the branch, and only then runs the writers. What a branch wrote in a generated file neither refuses it nor reaches `main`.
- An edit outside a page's generated region is judged as an edit of any other file, so a protected page still needs its person.
- The `regenerate` driver merges the text outside a region, and leaves a conflict there to be resolved.
- `mix gatehouse.hotfix.land` rewrites the generated files for a single branch too, not for a batch alone.
- `mix lagrange.ship` pushes past the push hook and runs that hook's tree check itself, as `mix gatehouse.hotfix.land` does.

## Non-Goals
- The `readonly` guard does not change: every other path it names stays refused.
- No new setting.

## Capabilities
### Modified Capabilities
- `landing`: `landing/FR-017`.

## Impact
`Gatehouse.Landing.guards/4`, `Gatehouse.MergeDrivers`, `Gatehouse.HotfixLand`, `Ops.Ship`, `priv/regenerate_merge.exs`; Lagrange marks its `openspec/specs/*/contract.md` files `merge=regenerate`.

## Consumers
- RESHER, Axonn and Reelsberry land through it. Cost: the pin raise; a landing registers the driver, any other clone by `mix gatehouse.merge_driver`. Escape hatch: leave a file unmarked, and it is judged as written.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| landings_refused_on_generated_files | 1 of the 2 branches of 2027-01-01 | 0 | `changes protected paths` lines of the landing logs that name a `merge=regenerate` file |
