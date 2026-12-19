## Why

Owner, 2026-12-19: one landing route with one set of checks, and a red base never blocks a green branch. The systemic review of 2026-12-19 (`~/manual/review-1219/landing.md`, defects D1-D7, D11, D12) found eight routes onto `main` with four static sets and no shared rule for "may main move".

Evidence: `packages/lagrange_loop/lib/lagrange/loop/land.ex:324` ran `Gatehouse.StaticCheck.run/1` with the loop's own env and gave its red `file: nil`, so `Lagrange.Loop.MainStatic.outside/2` could never call it the base's; `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:538` ran no static step at all and stopped the queue at a failed entry; `packages/lagrange_loop/lib/lagrange/loop/train.ex:104,269` pushed `green`; `packages/lagrange_loop/lib/lagrange/loop/train.ex:224` dequeued a failed entry with no record and removed its lane by force; `packages/lagrange_loop/lib/lagrange/loop/land.ex:188` moved the local base back over an unpushed merge; `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/lock.ex:58` removed a stale lock and so a second taker's fresh one. 12-19 tick evidence: `mix lagrange.upgrade` in a product failed on a red that was only main's because `Gatehouse.Reds` wrote static reds without a file, so `main_red/1` could not place them.

## What Changes

- **One landing check (`coding-loop/FR-10391`).** It extends `land-past-reds-the-base-already-has` (`coding-loop/FR-10312`) from the finish and landing grades to the static landing check. `Gatehouse.Landing.checks/2` runs the static steps on a landing's tree under `MIX_ENV=test` with the caller's other `MIX_*` unset; the runner's lander, the land queue (`Steps.landing/2` before its finish gate) and `mix gatehouse.hotfix.land` call it. The train pushes `main` only, never `green`. A scan test names every writer of `main` or `green`.
- **The base-red rule (`coding-loop/FR-10392`).** A finding refuses only when the base tip lacks it (step, file and text without numbers), the base's findings read once per base commit; `Gatehouse.Landing.refusing/2` is the rule, and `mix lagrange.upgrade`'s `main_red` uses it.
- **Follow never moves back (`coding-loop/FR-10393`).** A local base ahead of `origin` stays and its merges go with the next push, leased on `origin`'s value; a diverged one stays with an `unpushed:SHA` item.
- **A failed entry stops nobody and leaves with a record (`coding-loop/FR-10394`).** The lander skips an entry whose head failed and lands the entries behind it; the train's `superseded/5` logs a `superseded`/`returned` outcome and opens a `train:BRANCH:HEAD` item, and keeps a lane with uncommitted files.
- **One lander, idempotent (`coding-loop/FR-10395`).** A stale lock is removed only under a takeover guard and only while it is the stale text read; an entry whose branch ref is already in the base leaves as `superseded`/`merged`.
- **Static reds carry their files (`coding-loop/FR-10396`).** `Gatehouse.Reds.record/2` writes one row per file the red names.

## Non-Goals

- Making the queue's prepush asynchronous (grant 29); the queue still runs `handback` and `prepush` after the landing check.
- `trainq hotfix`, `lgtrain.sh` and `mix lagrange.ship`/`lagrange.land`: named exceptions in the scan test, to call `mix gatehouse.landing.check` next.
- The converged-ledger watch step (review I2) and its property test over full watch ticks.

## Capabilities

### Modified Capabilities

- `landing`: `coding-loop/FR-10391` to `coding-loop/FR-10396` added.

## Metric

- Landings refused or repaired for reds `main` already has, on every route: target 0.

## Impact

- `packages/gatehouse`: `landing.ex` (new), `reds.ex`, `hotfix_land.ex`.
- `packages/gatehouse_openspec`: `land.ex`, `land/steps.ex`, `land/lock.ex`.
- `packages/lagrange_loop`: `land.ex`, `train.ex`.
- `packages/lagrange_gen`: `lagrange.upgrade.ex`.
