## Why

Owner rule of 2026-12-14 (grant 20), translated from the owner's Russian: "This must in no way stop or block development, it goes on! Problems are fixed only asynchronously! ... We need an approach where such a problem cannot arise at all. Remove every blocker from the development line except the precommit and the shared precommit after merges. Everything else is asynchronous."

Evidence on 178, 2026-12-14: `Lagrange.Loop.Invariants.main_finding/4` placed the hold `landing:resher` on a red prove of main (`packages/lagrange_loop/lib/lagrange/loop/invariants.ex:476`); `Lagrange.Loop.Land.held/2` then refused every landing (`packages/lagrange_loop/lib/lagrange/loop/land.ex:63`), and `packages/lagrange_loop/lib/lagrange/loop/plan_run.ex:197` and `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1457` parked each finished run as `landing:CHANGE`. RESHER main 77db0890 went red at 01:14 and every RESHER run that finished coding parked from then on. The watch placed the hold again on each tick while the prove stayed red, so a lift by hand did nothing.

## What Changes

- **Only precommit refuses a landing (`coding-loop/FR-10026` added).** The landing hold and `Land.held/2` go, with every caller: `Land.queued/5`, the runner's `landing:CHANGE` park, the plan landing, the queue's lander start (`Lagrange.Loop.Train.lander/3`) and the steward's `land`. The `hotfix` option that named the hold is no longer read.
- **A red main opens a fix item and holds nothing (`coding-loop/FR-1959` modified).** The fix item for the landing's owner stays; the hold goes.
- **A red base holds no train by default (`coding-loop/FR-1968` modified).** `land: [base_red:]` defaults to `:land`; `:rerun` stays as an opt-in.
- **A hold nothing places lifts itself (`coding-loop/FR-10027` added).** Each watch tick lifts the active `landing:` holds with `lifted_by: "platform"`, in one bulk update: no migration, and the holds standing on 178 go at the first tick after the deploy.
- **Withdrawn blockers.** `gates/FR-011` of `block-the-next-landing-on-a-red-full-run` and `verification/FR-1124` of `keep-main-clean-at-each-landing` are withdrawn in those proposals; their asynchronous parts stay.
- **The orchestrator skill says the rule once.** `lagrange-orchestrator` ("Holds and waits", `references/holds.md`, `references/lessons.md`): only precommit refuses; a red main, prepush or staging is a fix-forward lane, never a hold or a pause; the orchestrator never places a landing hold.

The inventory of every remaining refusal, with what each becomes, is in `design.md`. Rows marked "later" are tasks of this change left open.

## Non-Goals

- The gaming and readonly verdicts and the carried check (lane `lgrefuse-1214`); the gate, limits and host profile (lane `lgload-1214`).
- Machine capacity: account limits, heavy-run seats, load admission. They delay a start until a seat is free; they judge no verdict.
- A person's own pause (`mix lagrange.loop pause`, `steward` and `unprioritized` holds).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10026` and `coding-loop/FR-10027` (added), `coding-loop/FR-1959` and `coding-loop/FR-1968` (modified).

## Metric

- Landings refused or parked by anything but precommit: every finished RESHER run from 2026-12-14 01:14 on; target 0.

## Impact

- `packages/lagrange_loop`: `land.ex`, `invariants.ex`, `runner.ex`, `plan_run.ex`, `train.ex`, `steward/host_actions.ex`, `hold_lift.ex`.
- `packages/gatehouse_openspec`: `land/train.ex`; the orchestrator skill.
- `openspec/changes/block-the-next-landing-on-a-red-full-run/proposal.md`, `openspec/changes/keep-main-clean-at-each-landing/proposal.md`.
