## 1. Own parks only

- [ ] 1.1 Write `coding-loop/FR-715/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/stream_own_parks_test.exs` over event rows built in the store; S1 and S2 are red on the base. Then read causes and the load samples in `Lagrange.Loop.StreamCost`, add `park_min` to `Lagrange.Loop.Config`, and lift a stale hold at tick in `Lagrange.Loop.Watch`. Oracle: a window that counts host parks holds the stream of S1. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/stream_own_parks_test.exs test/lagrange/loop/stream_cost_test.exs` green, S1 and S2 red on the base.

## 2. Route the other parks

- [ ] 2.1 After 1.1, write `coding-loop/FR-716/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/host_park_item_test.exs`, then open and close the keyed host item from `Lagrange.Loop.Steward`. Oracle: an item keyed by stream opens six items for the six streams of S1. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_park_item_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, re-read each active `stream:` hold on the RESHER and Lagrange watches by park cause and record the own share under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate hold-a-stream-only-for-the-parks-its-agents-caused --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
