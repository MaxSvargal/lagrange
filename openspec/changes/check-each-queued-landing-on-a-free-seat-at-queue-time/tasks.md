## 1. The pre-gate

- [ ] 1.1 Write `coding-loop/FR-970/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/land_pregate_test.exs` over a bare remote and two branches in a temp dir, with a stub seat for S2 (it answers the end lines of `gates/FR-094` and `testing/FR-1572`); both are red on the base. Then add `Lagrange.Loop.Pregate` (merge-tree against the base and the earlier entries, then one lane gate precommit on a seat; the cheap list is the seat's, `gates/FR-094`) and the `pregate` field of the queue entry in `Gatehouse.OpenSpec.Land`. Oracle: a check against the base alone passes S2 and fails S1. Fault-injection plan: skip earlier entries (caught by S1), write `ok` on a seat error (caught by S2), rerun on an unchanged base (caught by a third case counting seat calls). {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/land_pregate_test.exs test/lagrange/loop/land_queue_test.exs` green, S1 and S2 red on the base.

## 2. Waits and forming

- [ ] 2.1 After 1.1, write `coding-loop/FR-971/S1` and `S2` first in the same file; then the retry on exit 75 or `overload` and the order in `Lagrange.Loop.Train`. Oracle: a pre-gate that marks exit 75 red fails S1. Fault-injection plan: treat 75 as red (caught by S1), form by queue order alone (caught by S2). {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/land_pregate_test.exs test/lagrange/loop/watch_train_intake_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-each-queued-landing-on-a-free-seat-at-queue-time --strict`, then one 178 lane gate with the rehearse set the gate names. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
