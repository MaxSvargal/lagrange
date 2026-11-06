## Why

A flow's `map` cannot run a long provider job per item. `Flow.Runner.run_child/3`
treats `{:submitted, ref}` as `{:error, :job_in_map}`, takes no reservation for an
item, and sends any item failure to `failed/3`, which compensates the finished
stages and fails the whole run. A batch of ten generated clips therefore either
blocks a worker for its whole length or loses nine good clips to one bad one.

The first consumer is Reelsberry, whose batch video step in slice E needs per-item
jobs, per-item settlement and a run that survives one item's failure.

Depends on: none. `reserve-against-the-credit-balance` touches the same reservation
path, and either can land first (`design.md`).

## What Changes

- A map item may answer `{:submitted, job_ref}`. The item's job is polled or
  signalled on its own, the map joins when every item has ended, and other items
  keep running.
- `max_concurrency` counts open jobs, so a map with concurrency 4 holds at most four
  open jobs.
- A map's items are reserved together at dispatch, in one atomic reservation of the
  sum of their estimates. Each item holds its own share, settles it once and returns
  it if it fails. If the sum does not fit, no item starts and the run parks.
- A map may declare `on_item_failure: :continue`. A failed item is then recorded, the
  others finish, and the map ends with its results and the list of failures. The
  default stays today's behaviour.
- A job's deadline and cancellation work per item.
- A job's signal names the job, so a provider's completion reaches its item without
  waiting for the next poll.

## Non-Goals

- Taking credits from a tenant's balance. That is `reserve-against-the-credit-balance`.
- Retrying a whole map, or rerunning only its failed items after it ended. A product
  starts a new run or step for that.
- Compensating a finished item when a later item fails. Items stay as today, outside
  `failed/3`'s compensation.
- Nested maps, and a `flow` child per item.
- Partial starts (some items reserved, others waiting for money).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-600` (a map item may be an async job), `engine/FR-601`
  (a map's items are reserved together, and each settles its own share) and
  `engine/FR-602` (a map may keep going past a failed item). No living requirement
  states today's map behaviour, so nothing is modified.

## Consumers

one (incubating)

Principle XIII.1 would keep this in the product until a second consumer. It cannot
stay there, because the join, the stage rows and the run's state are the engine's.

Cost: two uses of existing step results, one map option, per-item rows at dispatch.
Escape hatch: a map that declares nothing new keeps today's behaviour, and a product can start one child run per item instead.

## Impact

- Apps: `lagrange_engine` and `lagrange_model_access`.
- `Lagrange.Engine.Flow.Runner`: `start_map`, `run_child`, `dispatch`, `check_job`,
  `submitted` and `joined`.
- `Lagrange.Engine.Flow.Dsl.Extension`: the map entity's new option.
- `Lagrange.ModelAccess.Media.signal/1`, whose payload today does not match the
  runner's lookup, and its settlement path.
- `Lagrange.Engine.Atlas`, which renders the new option.
- No migration. `Stage` already has `item`, `job_ref`, `reserved_usd` and `deadline_at`.
