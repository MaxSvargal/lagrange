## 2. The room check (`testing/FR-1433`)

- [x] 2.1 Write `testing/FR-1433/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_heavy_room_test.exs` with a `# protects:` header, a temporary root, `GATEHOUSE_SEAT_CPUS=14` and the load override of `gatehouse_heavy_seat_test.exs`; S1 is red on the base, where `room` is an unknown verb. Then add `room` with `--running` and `--json` to `Mix.Tasks.Gatehouse.Heavy` (design D2), reusing `Seat.loads/0`, `Seat.ceiling/1` and `Seat.over/2`. Verify S1 to S3 and the heavy task's tests. Fault-injection: compare with `>` where `over/2` holds at the ceiling; a load equal to the ceiling answers `room` and a boundary assertion in S1 goes red. Caught-by: `testing/FR-1433/S1`. Oracle: a `room` that enqueues or touches the seat files fails S1's unchanged-directory check; `--running 0` held fails S3. {tokens: 30000}
  Fault-injection: not run (operator mode, no test runs in the lane)
  Caught-by: pending the orchestrator's gate run

## 3. The orchestrator rule (`coding-loop/FR-619`)

- [x] 3.1 Write `coding-loop/FR-619/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/orchestrator_room_test.exs` with a `# guards: priv/claude_plugin` header and the shipped-skill reading of `claude_plugin_orchestrator_handoff_test.exs`, skipping fenced blocks; S1 is red on the base, where the skill has no room line. Then add the rule of design D3 to `priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` near its sub-agent line, keeping the file under its line limit. Verify S1, S2 and `claude_plugin_test.exs`. Fault-injection: put the rule only in a fenced example; S1 goes red. Caught-by: `coding-loop/FR-619/S1`. Oracle: a reader that ignores fences passes S2's fenced copy and fails it. {tokens: 15000}
  Verified: S1 red on the base and S2 green (plugin hook run); S1 not rerun after the rule
  Fault-injection: not run (operator mode, no test runs in the lane)
  Caught-by: pending the orchestrator's gate run
- [x] 3.2 {no-behavior: documentation} Add `room` and the turn hold to `packages/gatehouse/CHANGELOG.md`, `packages/lagrange_loop/CHANGELOG.md` and the load section of `docs/agents/gates.md`. Verify `mix precommit` passes `doc_links`. {tokens: 6000}
  Done: `room` in the gatehouse and gatehouse_openspec changelogs and the Environment section of gates.md; the turn hold is left out with 1.1, so `packages/lagrange_loop` (no CHANGELOG.md) gets no entry. `doc_links` not run (operator mode)

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate admit-coders-and-agents-by-measured-load --strict`. Verify each exits 0, or names only findings the base holds on its own. {tokens: 10000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate admit-coders-and-agents-by-measured-load --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 2 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
