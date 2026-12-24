## 1. One entry

- [x] 1.1 Write `packages/lagrange_engine/test/lagrange/engine/flow/entry_test.exs` first for `engine/FR-574/S1`, red because `Flow.start/3` and `Flow.signal/4` do not exist. Verify it fails on the missing function only.
- [x] 1.2 Add `Flow.start/3` over `Flow.Runner.start/3` (admission and first step, with `scope`, `actor` and `subject`), keep `Flow.runs_for/2` and `Flow.status/2`, and `Flow.signal/4` calling `Flow.Signals` directly. Verify 1.1. Oracle: a `signal/4` that returns `:ok` without writing passes a test that only checks the answer, so S1 asserts the run reached `:done`.
- [x] 1.3 Write `test/lagrange/engine/api_signal_test.exs` for `engine/FR-574/S2` and the upgrader test `packages/lagrange_kernel/test/lagrange/product/upgrade/engine_entry_test.exs` for `S3`, then remove `Lagrange.Engine.signal/4`, the five `defdelegate`s and the port's pass-throughs, with one upgrade step. Verify both and `mix test` in the engine, kernel and web kit.

- [x] 1.4 List where Axonn and Reelsberry name `Flow.Runner`, `Workers.StageWorker`, `Admission` and `Run.Request.Refused`, and give each a public replacement behind `Flow` or `Port.AgentRuns` (a refusal is the facade's `%Refused{}`). Verify: after the upgrader runs, `mix gatehouse.tier --consumers` in both products lists none of the four; oracle: a refused start still leaves no run row.


## 2. Three domains

- [ ] 2.1 Print the D2 split (threads, runs, decisions, tuning) and read list from `Gatehouse.Graph.References` over Axonn and Reelsberry, saved in this change as `domains.tsv`. Verify every `define` Axonn calls is on a list.
- [ ] 2.2 Write `test/lagrange/engine/domain_surface_test.exs` for `engine/FR-575/S1` and `S2` first, with fixture products. Verify S1 red on `main`. {tier: standard}
- [ ] 2.3 Split `engine.ex` into the four domains of D2, tag the internal `define`s with their facades, and regenerate the snapshot. Verify 2.2, `mix test` in the engine and its dependents, and that the public function count is 40 or fewer, recorded as `MEASURED`.

## 3. Reactor step

- [ ] 3.1 Spike: in a scratch branch, run one Axonn flow step as a reactor and measure `Flow.Runner` lines that become dead. Record the result in `design.md` D3; if the 900-line target fails, write an SCR for the metric before 3.2. {tier: standard}
- [ ] 3.2 Write `test/lagrange/engine/flow/reactor_step_test.exs` for `engine/FR-576/S1` and `S2` first. Verify red on the unknown `reactor:` option. {tier: standard}
- [ ] 3.3 Add `reactor:` to the step entity by D3 and the refusal of `reactor:` with `transaction: true`. Verify 3.2. Oracle: running the reactor without `Reactor.run`'s undo passes S1 and fails S2 on the leftover row.

## 4. Products and gates

- [ ] 4.1 Run the upgrader on Axonn and Reelsberry and record Axonn's internal engine names (13 today) as `MEASURED`. Verify `mix prepush` in each.
- [ ] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate run-a-flow-through-one-deep-interface --strict`.
- [ ] 4.3 Remove `Lagrange.Engine.Run.Request.Refused` once Axonn pins a ref past 4.1: until then a product's `%Run.Request.Refused{}` pattern would stop its compile, and the upgrader compiles the product before it rewrites it. Verify `mix gatehouse.tier --consumers` in Axonn names none of it and the engine suite passes.
