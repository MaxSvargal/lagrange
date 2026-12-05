## 1. The wait and its cursor (`coding-loop/FR-1618`)

- [x] 1.1 Write `coding-loop/FR-1618/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/orchestrator_items_test.exs` over the test store; S1 and S2 are red on the base (`inbox` takes no `--wait`). Then add the cursor resource and migration, `Inbox.wait/3` and the `inbox --for --wait --client --from-start` options of `mix lagrange.loop`, and serve the call from the watch. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/orchestrator_items_test.exs --only fr1618` green (run on the check host).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:180 -- the wait took every item, not only the addressee's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_items_test.exs:43 -- "a wait returns at the first new item of its addressee"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:215 -- the cursor was read from process memory instead of the store row
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_items_test.exs:56 -- "a new session reads from the old cursor"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:203 -- the cursor moved when the wait timed out
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_items_test.exs:78 -- "a wait that times out prints nothing and keeps the cursor"

## 2. Lane ends (`coding-loop/FR-1619`)

- [ ] 2.1 {after: `coding-loop/FR-831` is built} Write `coding-loop/FR-1619/S1` to `S3` first in the same file over a temporary lane record, report file and a fake pid check; S1 and S2 are red on the base. Then add the tick reader of lane records to the watch. {tokens: 45000}
  Verify: `mix test test/lagrange/loop/orchestrator_items_test.exs --only fr1619` green (check host).
  Fault-injection: read the first marker line instead of the last (caught by S1 with a report holding an older FAILED line); open an item for a running lane with a Hand-back heading (caught by S3); skip `lane_gone` (caught by S2).
  Caught-by: `coding-loop/FR-1619/S1`, `S2`, `S3`.

## 3. Host faults and run ends (`coding-loop/FR-1620`)

- [ ] 3.1 Write `coding-loop/FR-1620/S1` to `S4` first in the same file with a fake fleet, fake unit lists, a fake lander lock and a fake `lagrange-lane-gate`; all are red on the base. Then add the unit, lander and gate-run readers, the `ignore_units:` key of the host profile, and the one-hour reopen bound. {tokens: 70000}
  Verify: `mix test test/lagrange/loop/orchestrator_items_test.exs --only fr1620` green (check host).
  Fault-injection: open a unit item for a host that did not answer (caught by S2); close an item without reading the unit again (caught by S1); count a live lander as gone (caught by S3); open a second `gate:R` item on the next tick (caught by S4).
  Caught-by: `coding-loop/FR-1620/S1` to `S4`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate raise-lane-ends-gate-runs-and-host-faults-as-orchestrator-items --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
