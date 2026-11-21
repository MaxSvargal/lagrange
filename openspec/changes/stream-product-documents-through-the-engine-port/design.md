## Context

The pins and sources read for this change:

- Lagrange main `8170318af`;
- Axonn `3c750c545`, pinned to Lagrange `9233b445d`;
- Reelsberry `9cc7d9279`.

The engine's chat run port joins history and live events in `Lagrange.Engine.Port.Subscription`. Its moduledoc names three hazards: a duplicate at the join, an early event, and another run's event. `Port.Live.subscribe/2` reads the run through the caller's scope first, and that read is the authorization. Axonn's design port meets the first two hazards for every variant it streams and solves them in two places: `Axonn.Design.Port.Broadcast` handles registration and the watermark, and `AxonnWeb.Live.Studio.CanvasStream.admit/2` handles the reorder buffer.

`run-a-flow-through-one-deep-interface` (approved) rewrites `Port.AgentRuns`, which calls `Subscription.absorb/2`.

## Goals / Non-Goals

**Goals:**

- A product streams seq-numbered items with the engine's join and writes no registry, watermark or buffer of its own.
- The chat run port and product streams share one ordering rule.

**Non-Goals:** see proposal.

## Decisions

### D1. `Stream.Join`: the ordering rule alone

`Lagrange.Engine.Port.Stream.Join` is a struct of `last_seq` and `pending`:

- `new(last_seq \\ 0)` opens it;
- `absorb(join, %{seq: seq} = item)` returns `{:ok, join, released}` or `:ignore` for a seen `seq`;
- `absorb_history(join, items)` folds an ordered replay and releases any held items it reaches.

It checks no key: a stream's key is its registry key, and `Subscription` keeps its own `run_id` clause.

- **Rejected: making `Subscription` public.** Its struct carries the chat port's adapter and `run_id`, and its items must be `EventView`s. A product would have to wrap chunks as fake events.
- **Rejected: a `key_of` option on the join.** A stream with one key per registry entry never sees another key's item. The chat port's check stays where its hazard is.

### D2. `Stream`: register, then replay

The rule is `Broadcast`'s, which `Port.Live` follows too: register before the replay read, so nothing is missed, and stamp `from_seq` so nothing is doubled.

- `subscribe(key, replay)` does `Registry.register(Lagrange.Engine.Port.Stream.Registry, key, ref)` in the calling process, then calls `replay.()`.
  - On `{:ok, items}` it returns `{:ok, %{key: key, ref: ref, from_seq: max_seq + 1}, items}`, with `from_seq` 1 for an empty replay.
  - On `{:error, reason}` it unregisters and returns `{:error, reason}`.
- `publish(key, item)` looks the key up at send time and sends `{:lagrange_stream, ref, item}` to each registered process.
- `decode/2` matches its own ref and `seq >= from_seq`, and returns `:ignore` otherwise.
- `unsubscribe/1` unregisters that ref and is idempotent.

The registry is an Elixir `Registry` with `keys: :duplicate`, partitioned by scheduler, so a subscriber's exit removes its rows.

- **Rejected: `Phoenix.PubSub` topics.** A topic broadcast has no "who is registered now" read, so the register-then-replay order cannot be stated. It would also widen the stream to the cluster, which no product asked for.
- **Rejected: keeping `Broadcast`'s storage callbacks.** They exist because each adapter kept its own list; one registry makes all three callbacks unnecessary. `Registry` also drops a dead subscriber, which `Broadcast` cannot.

### D3. The replay is the authorization

`Stream` takes no scope. A product passes its own scoped read as `replay`, as `Port.Live` reads the run before it subscribes. A refused read leaves no registration behind, so a process that cannot read a stream gets no live items either.

- **Rejected: a scope argument.** The engine cannot read a product's record, so it could only pass the scope through unread.

### D4. `Subscription` delegates

`Subscription.absorb/2` keeps its `run_id` clause, then calls `Stream.Join.absorb/2` on its `last_seq` and `pending`. The struct and its fields stay as they are, so `Port.Live` and the fake are unchanged. `absorb_history/2` delegates the same way.

- **Rejected: replacing `Subscription` with `Join`.** It is the chat port's contract type (`AgentRuns` callbacks name `Subscription.t()`), and `run-a-flow-through-one-deep-interface` is rewriting that port. Delegation leaves the type alone.

### D5. Enforcement

- Each scenario is in `proposed/contract.yaml`.
- `engine/FR-617/S1` runs the same out-of-order sequences through `Subscription` and `Join` and compares the releases.
- `mix gatehouse.api` holds the new public rows.

### D6. No stream declaration in the product DSL (decided 2026-11-21)

Decided 2026-11-21 by the orchestrator under the operator's standing best-practice instruction: option (a). A product streams a document through the two function modules of D1 and D2 alone. Only Axonn streams a document today, and a `stream :design, chunk: ..., key: :variant_id` line would add nothing the functions do not already do. Rejected: (b) a `streams` section the doctor and the playbook can list. A second product that streams a document reopens this as its own change.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Engine.Port.Subscription` rule and moduledoc table | Moved into `Stream.Join`; `Subscription` delegates |
| `Axonn.Design.Port.Broadcast` register-then-replay and watermark | The rule `Stream` publishes; the storage callbacks are not copied |
| Elixir `Registry` (`keys: :duplicate`) | Reused for the subscriber rows and exit cleanup |
| `Phoenix.PubSub` | Rejected (D2) |
| `Lagrange.Engine.Kernel.children/1` | Gains the registry child |

## Risks / Trade-offs

- [A product publishes from a process other than the one that numbers the items, and two publishers interleave] → `Join` holds the early one and releases in order, which is the hazard it exists for. Numbering stays the producer's.
- [`Registry.register/3` runs in the subscriber, while Axonn's `Cli` registered the caller's pid inside its GenServer] → `subscribe/2` registers in the caller and then calls the adapter for the replay, so register-before-replay still holds. A chunk appended between the two is in both, and `from_seq` drops the live copy.
- [A slow subscriber's mailbox grows] → This is unchanged from `Broadcast`, which also sends to a pid. Back-pressure is not in scope.

## Migration Plan

1. Land `Stream`, `Stream.Join`, the registry child and the delegation.
2. Axonn bumps the pin and moves `Cli`, `Fake` and `CanvasStream` onto them, then deletes `Broadcast`.
3. Rollback: the modules are additions, and the delegation keeps `Subscription`'s results. A product can keep its own join.

## Open Questions

None.
