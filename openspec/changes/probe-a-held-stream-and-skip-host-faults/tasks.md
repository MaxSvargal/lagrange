## 1. Host faults leave the window

- [ ] 1.1 Write `coding-loop/FR-499/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/host_fault_test.exs` and `coding-loop/FR-442/S5` and `S6` in `park_cause_test.exs`, with events built through `Lagrange.Loop.Runner.record/5` and a fixture host verdict stream for the `lost` and `env` rows; red while a `harness_fault` carries only `reason`. Then add `Lagrange.Loop.HostFault.classify/3` by design D4 (it reads the slot-fault park of `coding-loop/FR-629` as `env`; a park on a red base gets cause `base` and the base commit), call it from `Runner.record/5` for `verdict` and `harness_fault` events, read an event with no `cause` through it in `StreamCost`, drop `cause: host` from the window, and reread every active breaker hold by `loop` in `StreamCost.check/3` by design D5, lifting through `Holds.lift/3`. Add the grep test of design D6, Enforcement. Verify S1 to S4, FR-442/S5 and the existing `stream_cost_test.exs`. Fault-injection plan: classify a turn error that mentions the disk as `host`; S2's last case fails. Second: reread and re-place a hold that still breaches; S4's `stream:core` gets an event and fails. Oracle: a breaker that drops every `harness_fault` from the window passes S1 and fails S2 and S3. {tokens: 45000}

## 2. The probe

- [ ] 2.1 Write `coding-loop/FR-498/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/breaker_probe_test.exs` and rewrite `coding-loop/FR-031/S6` in `stream_cost_test.exs`, with an injected clock and a fake loop start; red while an expired breaker hold is lifted. Then make `HoldLift.due/2` skip `stream:` and `breaker:` targets, start the probe from `Lagrange.Loop.Watch` by design D1, end the loop after one task run in `Lagrange.Loop.Runner` by design D2, write `breaker_probe` and `breaker_probe_end`, extract the doubling of `Refusals.backoff/1` to take a first wait and a cap, and add `breaker_hold` (default 2 hours) and `breaker_hold_max` (default 48 hours) to `Lagrange.Loop.Config` by design D3. Verify S1 to S5, FR-031/S1 to S6 and the existing `refusals_test.exs` and `watch_test.exs`. Fault-injection plan: double the cool-off on a host outcome; S4's first event names 08:30 and fails. Second: read the cool-off from memory instead of the newest `breaker_probe_end`; S5's restart starts a second probe. Oracle: a watch that lifts the hold at the cool-off passes S2's lift and fails S1's "starts no loop of B". {tokens: 50000}

## 3. The held stream's line

- [ ] 3.1 Write `coding-loop/FR-500/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/breaker_view_test.exs`; red while `status` prints only the hold's placing reason. Then add `StreamCost.view/2` by design D6 and print it from `Lagrange.Loop.Status` (text and `json/2`) and from the `holds and budget` part of `Lagrange.Loop.Orchestrator.brief/2`, reasons cut to 120 bytes. Verify S1 to S4 and the existing `status_test.exs` and `orchestrator_test.exs`. Fault-injection plan: take the three oldest parks instead of the newest; S1 names r1 and fails. Second: count host events inside the share; S1's share is not 0.6 and fails. Oracle: a view that prints the hold's placing reason passes S4 and fails S1 and S3. {tokens: 35000}

## 4. Docs and skill

- [ ] 4.1 Document `breaker_hold`, `breaker_hold_max`, the probe and cause `host` in the `Lagrange.Loop.StreamCost` moduledoc, the `lagrange_loop` README's configuration table and the orchestrator skill's loop reference (a held stream lifts itself; `resume --stream` is for a person who knows the fault is fixed). Verify `mix precommit`'s `package_surface` step passes. {no-behavior: docs and skill text} {tokens: 10000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate probe-a-held-stream-and-skip-host-faults --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}

## 6. Measurement

- [ ] 6.1 On the staging loop host, count the changes held by a breaker hold (`stream:` or `breaker:`) from `mix lagrange.loop status --json` immediately before the deploy that carries this change, at the first tick after it, and 24 hours after it, with the holds lifted by `loop` (reread) and by `probe` in each interval. Record the three counts as `MEASURED <date>` in design.md, Evidence, and one line in `docs/agents/measurements.md`. Verify the after counts name only streams whose own park share exceeds `park_ceiling`. {no-behavior: measurement only} {tokens: 8000}
