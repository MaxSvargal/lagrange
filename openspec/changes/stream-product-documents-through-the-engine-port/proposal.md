## Why

A product that streams its own documents, such as Axonn's design canvas, needs the same join the engine port gives a chat run: replay what was recorded, then go live, with no chunk lost or doubled at the seam. The engine keeps that rule in `Lagrange.Engine.Port.Subscription` (`packages/lagrange_engine/lib/lagrange/engine/port/subscription.ex:80-101`), which is `:internal` and only takes a chat run's `EventView`. So Axonn wrote the join twice more:

- **A subscriber registry with a replay watermark.** `axonn@3c750c545:apps/axonn/lib/axonn/design/port/broadcast.ex:57-117` registers a subscriber, reads the replay after it, stamps `from_seq` one past the replay's highest `seq`, and drops anything below it. Both adapters implement its three storage callbacks: `axonn@3c750c545:apps/axonn/lib/axonn/design/port/cli.ex:236-250` and `axonn@3c750c545:apps/axonn/dev/fakes/design/port/fake.ex:378-408`.
- **The reorder buffer.** `axonn@3c750c545:apps/axonn_web/lib/axonn_web/live/studio/canvas_stream.ex:73-90` and `:119-124` copy `Subscription.absorb/2`: drop a seen `seq`, hold one above the next, release them in order. Its doc says it follows the engine's rule, but nothing makes the two stay the same.

The platform owns the hazard table in `Subscription`'s moduledoc, and every product that streams a document meets the same three hazards.

## What Changes

- **A public join for any seq-numbered stream** (`engine/FR-615`). `Lagrange.Engine.Port.Stream.Join` (`tier: :extension`) holds `last_seq` and the pending buffer. `absorb/2` takes any map with a positive integer `seq`: it drops a seen one, holds an early one, and returns what is now contiguous. `absorb_history/2` advances it over an ordered replay.
- **A public subscribe, publish and decode** (`engine/FR-616`). `Lagrange.Engine.Port.Stream`:
  - `subscribe(key, replay)` registers the calling process under `key` in the engine's stream registry, then calls `replay`. A `{:error, reason}` from `replay` unregisters and returns the error, so the product's scoped read stays the authorization. On `{:ok, items}` it returns a subscription stamped with `from_seq` and the items.
  - `publish(key, item)` sends to the processes registered under `key` at the time of the send.
  - `decode(subscription, message)` returns `{:ok, item}` for its own ref at or above `from_seq`, and `:ignore` otherwise.
  - A subscriber that exits leaves the registry with no call.
- **One rule in the engine** (`engine/FR-617`). `Port.Subscription.absorb/2` keeps its `run_id` check and delegates ordering to `Stream.Join`, so the chat run port and a product's stream cannot drift.
- **Adoption.** Axonn deletes `broadcast.ex`, its adapters' storage callbacks, and the canvas's `admit/2` and `drain/3`. Its `DesignStream.subscribe/2` callers keep their contract: the subscription becomes `Stream`'s, and the fold stays Axonn's. Reelsberry streams no document today and takes the pin only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: the engine port publishes its history and live join for any seq-numbered stream.

## Impact

- `lagrange_engine`:
  - new `Lagrange.Engine.Port.Stream` and `Lagrange.Engine.Port.Stream.Join`, both `tier: :extension`, with `api.snapshot` rows;
  - `Lagrange.Engine.Kernel.children/1` (`packages/lagrange_engine/lib/lagrange/engine/kernel.ex:12-22`) starts the stream registry;
  - `Lagrange.Engine.Port.Subscription.absorb/2` delegates to `Stream.Join`.
- **Order:** `run-a-flow-through-one-deep-interface` (approved) rewrites `Port.AgentRuns`, whose `absorb/2` (`packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:350-356`) calls `Subscription.absorb/2`. This change lands after it, so the delegation is written once against the port it leaves.
- Axonn, once it takes the pin:
  - deletes `apps/axonn/lib/axonn/design/port/broadcast.ex` and its test;
  - `apps/axonn/lib/axonn/design/port/cli.ex` and `apps/axonn/dev/fakes/design/port/fake.ex` call `Stream.subscribe/2`, `publish/2` and `decode/2`, and drop their subscriber lists;
  - `apps/axonn_web/lib/axonn_web/live/studio/canvas_stream.ex` keeps `open/3`, `open_revision/0` and `fold/2`, and holds a `Stream.Join` in place of `seq` and `pending`.
- Reelsberry: no code change.

## Non-Goals

- **A `stream` DSL in the product declaration.** No second product streams a document today; see Open Question 1 in the design.
- **Streams across nodes.** The registry is node-local, as Axonn's adapters are today. A cluster-wide stream over `Phoenix.PubSub` is a later change if a product needs one.
- **Moving the design adapters.** `Cli`, `Fake`, the recorder lanes and the fold are Axonn's product code. Only the join leaves.
- **Reelsberry's montage patches.** `reelsberry@9cc7d9279:apps/reelsberry/lib/reelsberry/render/editor.ex:255` dedupes a browser tab's patches by `last_seq` on the server. That is a different direction: the client numbers, the server keeps the last one, and no replay is joined.
- **Authorizing a stream key.** The platform cannot read a product's record. `replay` is the product's scoped read, and its refusal refuses the subscribe.

## Evidence

- **Lagrange**
  - `packages/lagrange_engine/lib/lagrange/engine/port/subscription.ex:26` tags the join `:internal`, and `:80-101` is the rule.
  - `packages/lagrange_engine/lib/lagrange/engine/port/live.ex:225-228` opens a subscription after the scoped read, then absorbs the history.
  - `packages/lagrange_engine/lib/lagrange/engine/port/event_view.ex:7` guarantees `seq` from 1. Axonn's chunks make the same guarantee.
- **Axonn**
  - `axonn@3c750c545:apps/axonn/lib/axonn/design/port/broadcast.ex:1-20` says it needs "a registry and one watermark", and is 118 lines.
  - `axonn@3c750c545:apps/axonn/lib/axonn/design/port/cli.ex:376-381` registers the caller's pid inside the adapter's GenServer, and `:1124` fans out from it.
  - `axonn@3c750c545:apps/axonn/lib/axonn/design/port/chunk_view.ex:40` makes `variant_id`, `seq` and `kind` required.
  - `axonn@3c750c545:apps/axonn_web/lib/axonn_web/live/studio/canvas/state.ex:1232` and `:1283` call `CanvasStream.admit/2` for designs and revisions.
  - `apps/axonn/lib/axonn/design/port/` is 7,869 lines. This change moves out only the join, about 160 of them.
- **Reelsberry**: no document stream (`reelsberry@9cc7d9279:apps/reelsberry_web/lib/reelsberry_web/studio/montage_live.ex:94` subscribes to PubSub topics, with no replay join).

## Consumers

- `apps/axonn/lib/axonn/design/port/broadcast.ex` in Axonn is the registry and watermark, and `apps/axonn_web/lib/axonn_web/live/studio/canvas_stream.ex` holds the reorder buffer.
  Cost: two small engine modules, a registry child, and a one-line delegation in `Subscription`.
  Escape hatch: a product can keep its own join. Nothing names it, and nothing refuses it.
- Reelsberry takes the pin. A future document stream there uses the same two modules.
