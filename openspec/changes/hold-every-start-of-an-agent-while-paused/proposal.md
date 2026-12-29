## Why

A person or the orchestrator pauses the whole loop so that nothing new runs: before a deploy, a repair of the host, a change of accounts. The pause (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:3806`) held only new changes. While it stood, the watch still started repairs of main, reviews and repairs of a landed train, and deliveries to answered and parked runs. A main proof the host had killed also counted as a red main and started a repair of code nobody had found wrong.

## Evidence

- `Lagrange.Loop.Watch.paused/1` was read in one place, the picker of new changes. `deliveries/5`, `train_review_start/2` and `Lagrange.Loop.MainRepair.start/3` never asked it.
- resher f9388b587, 2026-12-25: the whole proof was killed twice at the ceiling of its VM, exit 137, verdict `lost`. `lagrange-check` holds `failed` and `lagrange-green-failed` names the sha, which starts a repair.
- `Gatehouse.StaticCheck.run/3` gave every non-zero exit of `mix gatehouse.static` as red, the 75 of a host with no room among them.

## What Changes

- `coding-loop/FR-12296`: every start of an agent the watch makes asks the pause check the picker of changes asks.
- `coding-loop/FR-12297`: static steps the host stopped or had no room for judge no tip, so the next tick judges it again.
- `deployment/FR-12244`: `lagrange-green` writes no red marker for a proof the host refused, cancelled or killed, and proves a refused or killed one again.

Apps: `lagrange_loop`, `gatehouse`, `lagrange_host`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the watch of every product; a pause holds all its agents.
  - Cost: an answer given during a pause reaches its run only after the lift, and a red main stays red until then.
  - Escape hatch: `mix lagrange.loop resume` lifts the pause.
- `packages/gatehouse/lib/gatehouse/landing.ex`: a landing whose static steps were lost is refused as before.
  - Cost: none.
  - Escape hatch: none needed.

## Impact

- `lagrange_loop`: `Watch`, `MainRepair`, `MainStatic`. `gatehouse`: `StaticCheck`, `Landing`. `lagrange_host`: `lagrange-green`.
- Not covered: a loop a person starts with `mix lagrange.loop run`, and the restart systemd gives a loop unit that ran at the pause.
