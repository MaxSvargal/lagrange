## Why

Three defects met every product pin bump this week, and each needed a person who knew the workaround. `mix lagrange.upgrade` runs the task code of the pin it is leaving, so a fix to the task applies one bump late: Reelsberry's move to `de1debdb` ran the pin by hand and then the task again with `--from 29ab4a74`. The upgrade's restated-deps check and the `restated deps` gate step read different package sets, so they disagree about the same line: Reelsberry's `apps/reelsberry_web/mix.exs:42` names `phoenix_live_dashboard`, the upgrade reports it, and the gate says nothing. A fresh worktree's first test run fails until `MIX_ENV=test mix deps.get` fetches the test-only dependencies such as `lazy_html`.

## What Changes

- **The new ref's task finishes the bump.** `mix lagrange.upgrade <ref>` moves the pin and fetches, then runs itself again in a new VM from the new ref's code with `--from` the old ref. Every step after the pin, the restated check and the upgraders included, is the new ref's. A rerun with `--from` stays for a pin that moved by hand.
- **One package set for the gate and the bump.** `LagrangeGen.RestatedDeps` gains the rule both sides call: the packages the product's `mix.exs` files declare as dependencies, and each Lagrange package those declare, transitively, read at one ref. A name in a comment or a string no longer counts, and `live_optimistic` and `gatehouse` count on both sides. The upgrade's upgrader list and commit message take the same set.
- **The test entry fetches what the lock names.** A product's `test`, `precommit` and `prepush` aliases start with a step that runs `mix deps.get` in the alias's environment when `mix.lock` names a dependency the deps directory lacks. The generator writes it and the kernel's upgrade adds it to an existing product.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: the bump runs the new ref's task (`platform/FR-130`), and the gate and the bump read one package set (`platform/FR-131`).
- `testing`: a fresh checkout's first test run has the dependencies its lock names (`testing/FR-1009`).

## Impact

- `packages/lagrange_gen`: `mix lagrange.upgrade` (hand-off, package set), `LagrangeGen.RestatedDeps` (the package rule), `LagrangeGen.RestatedDeps.Check` (reads the rule instead of `Mix.Project.deps_paths/0`), `priv/base/mix.exs.eex` (the fetch step on the three aliases).
- `packages/lagrange_kernel`: a new `Lagrange.Product.Upgrade` step that adds the fetch step to an existing product's aliases, keyed to the commit that adds it.
- Products: Reelsberry and Axonn take the fetch step and the shared rule at their next bump. The bump onto this change still runs the old task, so that one bump ends with `--from` as today.

## Non-Goals

- No edit to a product repository. Each product takes the change through its pin.
- `--dry-run` keeps planning with the pinned task. It moves no pin, so there is no new code to hand off to.
- No change to which restatements block or report. `@hex_blocks` stays `false`.
- No rule on whether a product must name `lazy_html` itself. The fetch makes either choice work.
- No fetch for a dependency the lock does not name. A new dependency still goes through `mix deps.get` by hand.

## Relation to other changes

- `make-the-gates-agree` makes `mix lagrange.upgrade` carry the platform's versions into the product's locks (`platform/FR-108`). That step runs after the pin, so with this change it runs from the new ref on the first bump. Both changes edit `lagrange.upgrade.ex`; whichever lands second rebases onto the other. The restated-deps disagreement fits that change's theme, gates that disagree, but its scope is locks and generated files, so the requirement stays here.
- `forbid-restating-lagrange-deps` (archived 2026-11-05) added the check and the pre-pin step this change aligns. Its proposal already noted that the first bump runs the old task.
- `review-each-diff` is edited in the same commit to drop its dependency on a GitHub workflow, since the project runs no GitHub CI for now. Its pull-request comment becomes optional later work. Nothing in this change depends on it.

## Assumptions

- "Re-execs itself under the new pin" means a child `mix lagrange.upgrade` process after `deps.update lagrange` and `deps.get`, not loading the new ref's source into the running VM.
- The upgrade's report wording at 2026-11-03 was "reported", not a refusal. The defect is the disagreement, whichever side is stricter.
- The test-only gap is the one Mix creates for a path package loaded with `env: Mix.env()`: a `dev` fetch does not see that package's `only: :test` dependencies.

## Consumers

- Reelsberry: `apps/reelsberry_web/mix.exs` (the restated line the two checks disagree on) and its `mix.exs` pin, which `mix lagrange.upgrade` moves.
- Axonn: the same task moves its pin, and its `apps/*/mix.exs` files go through the same check.

Cost: one child `mix` process per bump, one package-set function in `LagrangeGen.RestatedDeps`, one alias step and one kernel upgrade step.
Escape hatch: `--from` still reruns the steps after a hand-moved pin, and a product may leave the fetch step out of its aliases.
