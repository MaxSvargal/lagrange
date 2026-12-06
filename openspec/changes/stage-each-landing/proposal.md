## Why

The owner, 2026-12-06 (translated): "Let's make a proposal and implement it. When tasks land, they deploy to staging right away, as soon as the agents hand in their work, not when everything waits for all the tests. Prepush is an asynchronous process: a task is done, it is on staging, and the tests are fixed in the background in parallel." Then: "Let's standardize and unify."

Today a landed change reaches staging only after three waits: the lander's finish gate runs `prepush` before it merges (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:29`: `gate_steps/0` is `[:handback, :prepush]`, and `mix lagrange.land --batch` waits on its batch prepush before the push), the staging deploy of `coding-loop/FR-045` waits again for a green `prepush` on the head's tree, and then for `quiet_minutes` (30) without a landing. A person reviewing staging sees work an hour or more after the agents handed it in, and one red test anywhere in the tree keeps every landed change off staging.

## What Changes

- **Staging follows each landing (`coding-loop/FR-045`, modified).** A base head is stable for staging when its tree passed the landing gate (the hand-back: precommit and the change's own tests) or `prepush`; a red or missing `prepush` no longer stops it. `quiet_minutes` defaults to 0. A deploy runs one at a time, and the landings that arrive during it go out together in the next one. A head a person pushed with no landing record still waits for its `prepush`, as today.
- **`prepush` runs on the base in the background (`coding-loop/FR-2122`).** The watch grades each new base head's tree apart from the tick, the newest head only. A red opens one fix item for the orchestrator naming the head and the failed steps, closed by the next green; it holds production deploys, which keep requiring a green `prepush` on the deployed tree, and never the staging deploy.
- **A landing waits for no `prepush` (`coding-loop/FR-2125`).** The land queue's finish gate is the hand-back alone, and `mix lagrange.land --batch` lands and pushes `main` once the hand-back gate passed on the merged tree; `green` moves only when the background `prepush` passes.
- **A landing outside the loop deploys staging too (`coding-loop/FR-2123`).** After the orchestrator's landing moves the base (`mix gatehouse.land run`, `mix lagrange.land --batch --push`), the lander runs the out-of-turn staging deploy for the new head under `--by orchestrator` and reports its result; a refusal or failure never undoes the landing.
- **Staging can name an instance (`coding-loop/FR-2124`).** `staging: [host:, instance:]` deploys and rolls back with `--instance NAME` (`deployment/FR-2213`), so a product's staging row beside production is a loop target.
- `coding-loop/FR-046` (rollback and hold on a failed staging deploy or smoke) is unchanged.

## Non-Goals

- Production deploys: they stay a person's act or the green-landing deploy of `deploy-a-products-main-after-its-green-landing`, both on a green `prepush` of the deployed tree.
- Fixing a red base automatically: `start-a-repair-run-on-a-red-main` owns the repair run; this change opens the item it can act on.
- Whether a red full run blocks the next landing (`block-the-next-landing-on-a-red-full-run`): unchanged here; see design, Related changes.
- The staging instance itself: `run-a-staging-instance-of-a-product`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `staging-deploy`: modifies `coding-loop/FR-045`; adds `coding-loop/FR-2122` to `coding-loop/FR-2125`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Staging` (stability rule, background grade, red item, `instance:`), `Lagrange.Loop.Config` (`quiet_minutes` default, `instance:`).
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Land.Steps.gate_steps/0`, the lander's deploy after a landing, the lane protocol and reviewer landing references.
- `ops/lib/land_batch.ex` (`mix lagrange.land --batch`): push after the hand-back gate, `green` after the background `prepush`, the staging deploy after the push.
- Apps: lagrange_loop, gatehouse_openspec, ops.
- Removed: the lander's `prepush` step and its remote proof (`coding-loop/FR-682`, `land: [proof:]`), which lose their only caller.
