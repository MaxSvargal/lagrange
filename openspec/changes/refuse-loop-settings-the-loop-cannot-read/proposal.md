## Why

On 2026-12-19 on 178 a RESHER commit set the loop's reviewer on the coder's model in `.gatehouse.exs`
(`incident.log`). The running `Lagrange.Loop.Config` refuses that, so the watch held every tick for about 50 minutes
with only a journal line: no gate refused the commit (it was pushed with `--no-verify`), and no alert reached the
orchestrator.

## Evidence

- `incident.log`: host 178, RESHER commit `057ba73a3` (2026-12-19 06:32 +03:00), `loop: [models: [coder: "opus",
  reviewer: "opus", fallback: "sonnet"]]`, refused by `Lagrange.Loop.Config` (`independent!/2`,
  `packages/lagrange_loop/lib/lagrange/loop/config.ex:1158`); the watch held each tick for about 50 minutes.
- The hold and its only trace: `packages/lagrange_loop/lib/lagrange/loop/pin.ex:203` (`settings/3`), whose `pin:<base>`
  item runs no `on_wait` (it passes an empty config, `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:834`).

## What Changes

- **`gates/FR-2001`: the settings step.** A gate step `settings` runs on a diff that changes `.gatehouse.exs` and
  refuses a file the running code does not load with every extension's validation, printing the refusal. The
  product preset's precommit and Lagrange's precommit and prepush hold it.
- **`deployment/FR-9355`: the mirror refuses unreadable settings on main.** The pre-receive hook of a mirror with a
  loop checkout loads a pushed `.gatehouse.exs` of `main` that changed with that checkout's compiled code and refuses
  the push with the refusal; it runs under `--no-verify`. A check that cannot run admits the push with a warning.
- **`coding-loop/FR-10243`: the watch alerts once.** The first tick that reads settings it cannot load opens one item
  for the orchestrator, keyed `settings-unreadable:<repo>`, naming the commit on the base and the refusal, which
  wakes the orchestrator's inbox wait; the item closes when the watch reads a readable tree of the base.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-2001` added.
- `deployment`: `deployment/FR-9355` added.
- `coding-loop`: `coding-loop/FR-10243` added.

## Metric

- Watch minutes held by settings the running code refuses: about 50 on 2026-12-19 (RESHER). Target 0.
- Owner: orchestrator.

## Impact

- The app gatehouse: `Gatehouse.Config` (`check/1`), `Gatehouse.Steps` (`settings`), `Gatehouse.Preset`.
- The app lagrange_loop: `Lagrange.Loop.Pin` (`settings/3`, `settled/1`).
- The app lagrange_host: the `loop_host` role's `lagrange-msgcheck-pre-receive` and `mirrors.yml`
  (`lagrange-settings-check` in each mirror with a loop checkout).
- `ops`: `Ops.Gates` lists the step; `ops/baselines/gate_steps.tsv` gains its rows (`gate_incident:` cites
  `incident.log`).
