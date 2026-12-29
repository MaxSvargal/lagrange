## Why

The owner, 2026-12-07 (translated): "I approve everything, go ahead", approving "a red main starts a fix lane by itself": when the proof of a mirror's `main` fails, the platform starts the fix-forward by itself, and no person or orchestrator has to notice.

On 2026-12-07 Lagrange `main` had been red for days: `lagrange-green-full` in `/srv/git/lagrange.git` on 178 recorded a failed nightly proof every night and `green` stayed at 4e546820f, so the forward to 217 and to GitHub held `main` back (`deployment/FR-443`, `deployment/FR-1529`). The RESHER train 1 stayed red for hours. Nobody acted until the orchestrator looked. Every signal the platform has today only tells someone: the `Red main:` status line (`coding-loop/FR-238`), the watch's `red_base` item after `red_minutes` (`coding-loop/FR-274`), the health pass's `green:behind` and `green:proofs` alerts (`coding-loop/FR-1648`), and the `main-red` and `fixforward` alerts of the land queue's record (`coding-loop/FR-1968`, `coding-loop/FR-1969`). The verdict reactor's `code` rule starts its fix lane through the command `LAGRANGE_REACT_LANE` names (`coding-loop/FR-355`, `packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex:246`), which no host sets. See design.md, Evidence.

## What Changes

- **`coding-loop/FR-2230`: a failed proof of main keeps one repair item per sha.** Each watch tick reads the mirror's `lagrange-green-failed` (`deployment/FR-258`) and a `failed` row of `lagrange-green-full` (`deployment/FR-295`). A red sha opens one `main_repair` item keyed `main-repair:SHA` holding the log; a newer failing sha closes the older item as superseded and keeps the time main turned red; no failure recorded closes the item.
- **`coding-loop/FR-2231`: the item runs as a normal loop session.** The watch cuts `repair/repair-main-SHORT-N` from the base head with one generated change, approved under this rule, and starts it as `mix lagrange.loop run --unit` starts a change (`coding-loop/FR-662`): the pool's accounts, the limits, the gates and the loop's own landing, which lands through main's own red (`coding-loop/FR-1968`). One session at a time; a landed session starts no other; after two sessions end unlanded none starts again for that sha. The task says never to skip, quarantine or exclude a test or raise a timeout. A run continued from a named branch validates its change in that branch's tree.
- **`coding-loop/FR-2232`: the health pass alerts on a late or failed repair.** An open repair item whose main has been red `loop: [health: [red_minutes:]]` (default 120) or longer is the alert `main-repair:red:REPO`; one whose sessions ended unlanded twice is `main-repair:failed:REPO` (`coding-loop/FR-1616`, `coding-loop/FR-1617`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-2230, coding-loop/FR-2231 and coding-loop/FR-2232 (added).

## Non-Goals

- Proving main: `lagrange-green` and its markers are unchanged (`deployment/FR-258`, `deployment/FR-262`, `deployment/FR-295`).
- The forward's hold (`deployment/FR-443`, `deployment/FR-1529`): a repaired main is forwarded once its proof passes, as today.
- Folding the `red_base` item of `coding-loop/FR-274` into the new alert: both stay; a later change may retire one.
- The train queue's `HOTFIX-RED` fix-forward file (`deployment/FR-1683`): a red train proof of main reaches this rule through the same markers.
- Reverting a red main: a repair is always forward.

## Metric

- Now: a red main waits for a person; on 2026-12-07 for days. Target: a repair session starts on the first watch tick after the failed proof is recorded, and an alert reaches the orchestrator after 2 h of red at most.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/main_repair.ex` (new), `packages/lagrange_loop/lib/lagrange/loop/health_pass/main_repair.ex` (new), `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/main_repair_test.exs` (new), `packages/lagrange_loop/test/lagrange/loop/runner_from_test.exs`.
