## 1. The join

- [ ] 1.1 Add `Lagrange.Engine.Port.Stream.Join` with `new/1`, `absorb/2` and `absorb_history/2`, tagged `tier: :extension`, and `test/lagrange/engine/port/stream_join_test.exs`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/port/stream_join_test.exs`. Oracle: `engine/FR-615/S1` and `S2` pass. {tokens: 20000} {tier: standard}
- [ ] 1.2 Make `Port.Subscription.absorb/2` and `absorb_history/2` delegate ordering to `Stream.Join`, and add `test/lagrange/engine/port/subscription_join_test.exs` with the generated sequences. Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/port/subscription_join_test.exs test/lagrange/engine/port/agent_runs_test.exs`. Oracle: `engine/FR-617/S1` passes, and the existing port tests still pass. {tokens: 20000} {tier: standard}

## 2. Subscribe and publish

- [ ] 2.1 Add `Lagrange.Engine.Port.Stream` with `subscribe/2`, `unsubscribe/1`, `publish/2` and `decode/2`, tagged `tier: :extension`, and start `Lagrange.Engine.Port.Stream.Registry` from `Lagrange.Engine.Kernel.children/1`. Add `test/lagrange/engine/port/stream_test.exs`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/port/stream_test.exs`. Oracle: `engine/FR-616/S1` to `S4` pass; with the register moved after `replay`, S1 loses item 3. {tokens: 40000} {tier: standard}
- [ ] 2.2 Run `mix gatehouse.api --write` for the two modules, and add their entry to the engine's usage rules beside the chat run port. Verify: `mix gatehouse.api` reports no drift. Oracle: the engine snapshot lists `Stream.subscribe/2`, `publish/2`, `decode/2`, `unsubscribe/1` and `Stream.Join.absorb/2`. {tokens: 10000}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. Oracle: the gate's own report. {no-behavior: gate runs} {tokens: 10000} {tier: standard}

## 4. Adoption

- [ ] 4.1 Axonn: bump the pin. Move `Axonn.Design.Port.Cli` and `Axonn.Design.Port.Fake` onto `Stream.subscribe/2`, `publish/2` and `decode/2`, and drop their subscriber lists and `Broadcast` callbacks. Make `AxonnWeb.Live.Studio.CanvasStream` hold a `Stream.Join` in place of `seq` and `pending`, and delete `admit/2` and `drain/3`. Delete `broadcast.ex` and `broadcast_test.exs`. Verify: `apps/axonn/test/axonn/design/port/` and `apps/axonn_web/test/axonn_web/live/studio/canvas_stream_test.exs` pass, scoped. Oracle: `git grep -n "Design.Port.Broadcast\|def admit(" apps` is empty, and the canvas stream test's out-of-order and duplicate cases still pass. {tokens: 80000}
- [ ] 4.2 Reelsberry: bump the pin. Verify: its scoped engine tests pass. Oracle: no Reelsberry file changes beyond the pin. {tokens: 5000}
