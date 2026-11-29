## ADDED Requirements

### Requirement: `engine/FR-615` — a public join orders any seq-numbered stream

`Lagrange.Engine.Port.Stream.Join` SHALL be tagged `tier: :extension`. `absorb(join, item)` SHALL take any map with a positive integer `seq`. It SHALL return `:ignore` for a `seq` at or below `last_seq`, hold an item above the next `seq`, and return `{:ok, join, released}` with every item now contiguous, in `seq` order. `absorb_history(join, items)` SHALL advance it over an ordered list and release any held items the list reaches.

#### Scenario: an early item waits for the gap {#engine/FR-615/S1}
- **GIVEN** a join opened at 0
- **WHEN** items with `seq` 2, 3 and 1 are absorbed in that order
- **THEN** the first two absorbs release nothing, and the third releases 1, 2 and 3 in that order

#### Scenario: an item seen in the replay is dropped live {#engine/FR-615/S2}
- **GIVEN** a join that absorbed a history of `seq` 1 and 2
- **WHEN** the item with `seq` 2 is absorbed again
- **THEN** it returns `:ignore`, and the join's `last_seq` is still 2

### Requirement: `engine/FR-616` — a product subscribes to and publishes its own stream

`Lagrange.Engine.Port.Stream` SHALL be tagged `tier: :extension`. `subscribe(key, replay)` SHALL register the calling process under `key` before it calls `replay`. On `{:ok, items}` it SHALL return a subscription whose `from_seq` is one past the highest replayed `seq`, together with the items. On `{:error, reason}` it SHALL leave no registration and return the error. `publish(key, item)` SHALL send to the processes registered under `key` at the time of the send. `decode(subscription, message)` SHALL return `{:ok, item}` only for the subscription's own ref and a `seq` at or above `from_seq`. A process that exits SHALL leave the registry without a call.

#### Scenario: an item published during the replay arrives once {#engine/FR-616/S1}
- **GIVEN** a key with items 1 and 2 recorded, and a `replay` that publishes item 3 and returns items 1 to 3
- **WHEN** a process subscribes and then decodes its mailbox
- **THEN** it receives items 1 to 3 from `subscribe/2`, and `decode/2` ignores the live item 3

#### Scenario: a refused read subscribes nothing {#engine/FR-616/S2}
- **GIVEN** a `replay` that returns `{:error, :forbidden}`
- **WHEN** a process subscribes and an item is then published under the key
- **THEN** `subscribe/2` returns `{:error, :forbidden}`, and the process receives no message

#### Scenario: a later subscriber gets only later items live {#engine/FR-616/S3}
- **GIVEN** two processes, one subscribed before item 1 is published and one after
- **WHEN** item 2 is published
- **THEN** both decode item 2, and only the first decodes item 1

#### Scenario: an exited subscriber leaves the registry {#engine/FR-616/S4}
- **GIVEN** a subscribed process that exits
- **WHEN** an item is published under its key
- **THEN** the registry lists no process for the key

### Requirement: `engine/FR-617` — the chat run port orders with the same join

`Lagrange.Engine.Port.Subscription.absorb/2` and `absorb_history/2` SHALL keep their `run_id` check and order events through `Lagrange.Engine.Port.Stream.Join`. For any sequence of one run's events, they SHALL release what `Join` releases for the same `seq`s.

#### Scenario: the two release alike {#engine/FR-617/S1}
- **GIVEN** generated sequences of `seq`s from 1 to 20, with repeats and reordering
- **WHEN** each sequence is absorbed by a `Subscription` as one run's `EventView`s and by a `Join` as maps
- **THEN** both release the same `seq`s in the same order
