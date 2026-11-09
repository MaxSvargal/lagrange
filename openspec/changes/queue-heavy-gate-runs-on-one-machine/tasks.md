## 1. The gate slot

- [ ] 1.1 Write `testing/FR-1181/S1` to `S7` first in `packages/gatehouse/test/gatehouse/gate_slot_test.exs` over real processes on test ports, red with no `priv/mix/gate_slot.exs`. Then write `Gatehouse.GateSlot` by design D1 to D5. Verify the file. Oracle: a second command waits behind a held slot, runs when the holder is killed, a child of the holder does not wait, and a scratch project compiles nothing while it waits.

## 2. The repository's commands

- [ ] 2.1 Write `testing/FR-1181/S8` first in `ops/test/gate_slot_aliases_test.exs`, red on the current `mix.exs`. Then load `gate_slot.exs` in the root `mix.exs` and wrap its gate aliases by design D6, the lane sets as alias rows. Verify the file. Oracle: `mix precommit` with every slot held prints the wait line before any compile.
- [ ] 2.2 Name the gate slot in `docs/agents/testing-runs.md` and `packages/gatehouse/CHANGELOG.md`.

## 3. Measurement and gates

- [ ] 3.1 Time four simultaneous `mix precommit --base origin/main` on one tree, with `GATEHOUSE_GATE_SLOTS=4` and with `GATEHOUSE_GATE_SLOTS` unset, and record both in design.md, "Measurement". {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit`, `mix openspec.check` and `openspec validate queue-heavy-gate-runs-on-one-machine --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
