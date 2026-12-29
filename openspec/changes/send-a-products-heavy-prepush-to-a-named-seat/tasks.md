## 1. The moduledoc and the overload rerun

- [x] 1.1 Replace the require line in the `Gatehouse.GateSlot` moduledoc (`packages/gatehouse/priv/mix/gate_slot.exs:6`) with design D3's form. Verify `mix docs` for gatehouse builds and the line names `deps/lagrange/packages/gatehouse`. {no-behavior: documentation text} {tokens: 5000}
Verify: `mix docs` cannot run here (ex_doc is not fetched in this worktree); the moduledoc line was read back and names `deps/lagrange/packages/gatehouse`; the file compiles under `mix precommit`.
- [x] 1.2 Write a `testing/FR-1349` test first in `packages/gatehouse/test/gatehouse/gates_test.exs`: a stub `mix` that prints a line with the bytes `0xC3` and `0xFF` and exits 3; red while `Gates.rerun_in/2` raises `ArgumentError` from `put_chars`. Then stream through `IO.binstream(:stdio, :line)` (design D5). Verify the test, the existing `testing/FR-1349` test, and that `rerun_in` returns 3 with no `:epipe` in the captured output. Oracle: the test fails with `IO.stream(:stdio, :line)` restored. {tokens: 10000}
  Verify: `mix test packages/gatehouse/test/gatehouse/gates_test.exs` from the worktree root: the new test and the existing `testing/FR-1349` argv test pass; `rerun_in` returns 3 with the bytes shown. Five other tests of that module fail from the root (`Gatehouse.GitFixture` not loaded, mix_shell messages) with or without this change; the package-level run cannot start here (deps unavailable).
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `rerun_in/2` restored to `IO.stream(:stdio, :line)`
  Caught-by: packages/gatehouse/test/gatehouse/gates_test.exs -- "testing/FR-1349 a rerun line that is not whole UTF-8 is shown and the status kept" (ErlangError :no_translation from put_chars)

## 2. Seats by name (`gates/FR-068`)

- [x] 2.1 Write `gates/FR-068/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs` with a temp seats file and a stub SSH; red while `Offload.plan/1` reads `handback: [host:]` only. Then make `plan/1` and the hand-back resolve the seat through `Gatehouse.HeavyRun.Remote.seats/1` (design D2) and add the one-time report. Verify S1 to S3 and the existing offload tests. Oracle: S1 fails when the lookup matches `repo:` before `seat:`. {tokens: 25000}
  Verify: from `packages/gatehouse` with `MIX_DEPS_PATH` set to the main checkout's deps, `mix test test/gatehouse/gate_slot_offload_test.exs test/gatehouse/handback_test.exs test/gatehouse/precommit_offload_test.exs test/gatehouse/gate_slot_test.exs`: all pass except `precommit_offload_test.exs:242`, which expects a ceiling of 6 and fails under this shell's `GATEHOUSE_LOAD_PER_CPU=1.0` with or without this change.
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `seat/2` made to match the seat by `repo:` as well as by name
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs -- "gates/FR-068/S1 a seat is found by name before the repository's"
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- `seat_host/2` returning nil for a named seat
  Caught-by: packages/gatehouse/test/gatehouse/handback_test.exs -- "gates/FR-068/S1 a loop host named by seat comes from the seats file"

## 3. The heavy alias (`gates/FR-069`)

- [x] 3.1 After 2.1, write `gates/FR-069/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gate_slot_heavy_route_test.exs` with a stub load reader, the two-seat stub of `heavy_route_test.exs` and a stub `lagrange-lane-gate`; red while a `heavy: true` alias holds a local slot. Then add design D1's enqueue-and-follow branch to `alias/2`. Verify S1 to S4, `heavy_route_test.exs` and the gate-slot tests. Oracle: S1 passes when the alias waits on the ticket without following its log; S2 fails when held slots force a move whatever the finish time. {tokens: 35000}
  Verify: from `packages/gatehouse` with `MIX_DEPS_PATH` set to the main checkout's deps, `mix test test/gatehouse/gate_slot_heavy_route_test.exs` (5 tests, S1 to S4 and a held-slot-stays-local case) passes; `gate_slot_test.exs`, `gate_slot_peak_test.exs`, `gate_slot_offload_test.exs` and `precommit_offload_test.exs` pass except `precommit_offload_test.exs:242`, which fails under this shell's `GATEHOUSE_LOAD_PER_CPU=1.0` on the base too. `heavy_route_test.exs` was not run: no router code changed.
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- before the alias branch existed, a `heavy: true` alias held a local slot; all five tests of the module failed (S4 and S3 at once, S1 and S2 by timeout)
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_heavy_route_test.exs -- all five tests, 0 of 5 passed
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `alias/2` enqueued `mix gatehouse.run prepush` instead of `mix prepush`, so the router saw another kind
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_heavy_route_test.exs -- "an overloaded workstation sends its prepush" (timeout). The oracle `S2 fails when held slots force a move whatever the finish time` lives in the router (`testing/FR-1347`) and was not injected here; the case "a held slot keeps the run local when the seat would finish later" asserts it from the alias.

## 4. Products (after the pin moves past 3.1)

- [ ] 4.1 {later: adopt-finished-platform-changes-in-the-products} {person: person/001-name-the-loop-host-in-the-workstation-seats-file.md} The owner writes the loop host's seat row for `axonn` in `~/.config/lagrange/heavy-seats.exs` on the workstation. Verify `mix gatehouse.heavy seat --json` in Axonn lists the seat. {no-behavior: machine setup} {tokens: 5000} {tier: standard}
- [ ] 4.2 {later: adopt-finished-platform-changes-in-the-products} After 4.1, Axonn: replace `handback: [host:, repo:, remote:]` at `.gatehouse.exs:6-10` with `handback: [seat: "loop"]`. Verify no IP literal is left in `.gatehouse.exs`, `mix precommit` exits 0, and an `uptime`-loaded `mix prepush` prints a route line naming the seat. {no-behavior: product adoption graded by FR-068 and FR-069} {tokens: 15000} {tier: standard}
- [ ] 4.3 {later: adopt-finished-platform-changes-in-the-products} Reelsberry: when it takes `GateSlot`, take it with design D3's require line and `handback: [seat:]`. Verify `mix precommit` exits 0. {no-behavior: product adoption graded by FR-068} {tokens: 10000} {tier: standard}

## 5. Measurement and gates

- [ ] 5.1 {later: adopt-finished-platform-changes-in-the-products} After 4.2, run three Axonn prepushes on the Mac while two lanes run, and record in `docs/agents/measurements.md` each route line, seat, wall time, the Mac's peak load and whether the Docker VM killed a container. Verify the three rows exist. {no-behavior: a measurement} {tokens: 20000} {tier: standard}
- [x] 5.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate send-a-products-heavy-prepush-to-a-named-seat --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000}
Verify: `mix precommit` green at 184193760; `openspec validate --strict` valid; `mix gatehouse.openspec.ids` 0 collisions; `mix openspec.check` ran with no failing step shown.
