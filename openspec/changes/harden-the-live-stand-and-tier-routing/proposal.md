## Why

The live stand prices and caps real model calls, and tier routing picks a model per task. Eight defects leave the stand's figures wrong, its tunings open, or a run stalled:

- The stand's budget check runs after a call's usage arrives, so one large call overshoots the budget (`packages/lagrange_loop/lib/lagrange/loop/stand/live.ex:77`).
- `turn/2` prices every call of a turn at the request's model, so a scout subagent call or a fallback switch is priced at the wrong rate (`packages/lagrange_loop/lib/lagrange/loop/stand/live.ex:82`).
- A tuning matches a run by the model of its last turn of a role (`packages/lagrange_loop/lib/lagrange/loop/stand/score.ex:82`), so a run whose last turn ran on another tier never matches and the tuning stays open (`stand/tuning.ex:92`).
- `Tuning.apply/2` overrides only `:model` and `:effort`, keeping the old entry's `window`, `max_output` and `max_budget_usd`, and reads every setting on each call (`stand/tuning.ex:26`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2959`).
- A gate task given an answered parked run starts a fresh run in `gate_close`, leaving the parked one open (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2229`, `:2275`).
- `family_held` skips a gate task whose model family is held, though the task runs no model (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:866`).
- A text-only limit refusal always holds the whole account, even when the text names a model family (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:266`).
- A scenario directory whose path holds an apostrophe breaks the stand's stub scripts (`packages/lagrange_loop/lib/lagrange/loop/stand/world.ex:196`).

## What Changes

- **`coding-loop/FR-2246`**: the live stand passes the remaining budget to the CLI as its per-turn cost cap, and prices each call by its own model.
- **`coding-loop/FR-2247`**: a tuning matches a run when any turn of the tuned role read the value, and ends when it is open past a window with no matching run.
- **`coding-loop/FR-2248`**: a tuned model takes its figures from `Lagrange.Models`, and the runner reads the settings once per turn.
- **`coding-loop/FR-2249`**: a gate task given an answered parked run closes that run.
- **`coding-loop/FR-2250`**: a gate task that runs no model is never skipped for a held model family.
- **`coding-loop/FR-2251`**: a text-only limit refusal that names a model family holds that family.
- **`coding-loop/FR-2252`**: the stand's stub scripts quote every path.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2246` to `coding-loop/FR-2252` (added).

## Non-Goals

- New tunable keys or new tiers.
- Changing what a hold on a whole account does.

## Metric

- `live_stand_spend_overshoot_and_open_tunings`: USD a live run spends past its budget, plus tunings open past their window.
  - Baseline: measured by the first live run after this lands, against the figures of the last one.
  - Target: 0 overshoot; 0 tunings open past their window.
  - Guard: the package suite's wall time rises by at most 10 seconds.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/stand/live.ex`, `tuning.ex`, `score.ex`, `world.ex`.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `agent/stream.ex`.
- Tests under `packages/lagrange_loop/test/lagrange/loop/`.
- Products: none has to change.
