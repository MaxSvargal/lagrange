## Why

The systemic review of 2026-12-19 (`~/manual/review-1219/test-architecture.md`, section 6.3 and lane L5 of 6.8) designs a production rehearsal: a real copy of the loop runs a candidate commit on a generated scratch product with a scripted CLI coder that costs no model tokens, then asserts end invariants, among them that no turn's environment leaks the loop service's variables (incident class R1). Nothing generates such a product today, and the stand's coders are Elixir modules (`Lagrange.Loop.Stand.WorldCoder`) or a replay keyed by a global turn counter (`Lagrange.Loop.Stand.ReplayCli`), so parallel slots cannot share one, the real `Lagrange.Loop.Agent.Cli` is skipped, and no turn's environment is seen. See design.md, Evidence.

## What Changes

- **A scratch product from a seed (`testing/FR-12192`).** `Lagrange.Loop.Stand.ScratchProduct.changes/2` returns N approved changes of T tasks (default 8 and 3) for `Lagrange.Loop.Stand.Fixture.repo!/3`, byte-equal for one seed. Each task's module and test wait under `rehearsal/CHANGE/TASK/`; `rehearsal/CHANGE/script` holds the change's scripted actions; the seed scripts two tasks red then green and one task that commits itself.
- **`rh-claude`, a scripted agent CLI (`testing/FR-12192`).** `Lagrange.Loop.Stand.RhCli.install!/1` writes a shell CLI the real `Agent.Cli` runs as its executable. It keys each turn by the prompt's `Change:` and `Tasks:` fields and the role, so slots run it in parallel; it plays `edit`, `fail`, `commit`, `hang S`, `ask TEXT` and `exit N TEXT`, answers a reviewer `pass`, and dumps each turn's `pwd` and environment to a probe file.
- **The World runs it (`testing/FR-12192`).** `Lagrange.Loop.Stand.World.new/3` takes `cli: PATH`: coder and reviewer go through `Agent.Cli` with that executable.

## Non-Goals

- The `mix lagrange.loop rehearse.product` command, a product with its own `mix.exs` and real gate steps, and the orchestrating `rehearse.prod` (lanes L6 and L7).
- Spin, limit text and stream-json usage actions beyond one call per turn: L7 adds them with its faults.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-12192` (the rehearsal's scratch product and scripted CLI).
