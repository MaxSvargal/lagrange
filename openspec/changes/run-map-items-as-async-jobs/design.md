## Context

`start_map/2` records the map stage with `checks` as the number dispatched, and
enqueues up to `max_concurrency` children. `run_child/3` adds `item` to the state and
calls `body/3`. On `{:ok, output}` it records the child and calls `join/4`, which locks
the map stage `FOR UPDATE`, dispatches the next item and, when `children/3` reaches the
count, writes `results` and calls `settled!`. `{:submitted, _}` becomes
`{:error, :job_in_map}`. `failed/3` retries under `attempts`, then compensates every
finished non-item stage and calls `Engine.fail_run`.

A top-level step's path is `reserve/3` (calls `module.estimate/2`, then `Budget.reserve`,
and parks on `{:parked, limit}`), `submitted/5` (calls `Engine.wait_run!`) and `check_job/3`
(reads `job_result`, ends in `settled!`). `dispatch/2` routes a stage holding a `job_ref`
to `check_job/3`. `run_child` reserves nothing.

Two defects sit on the path this change opens. `Media.signal/1` sends
`%{"job_id", "status"}`, while `job_result/4` looks for `%{"job_ref" => ref}` and reads
`payload["result"]`, so a media signal never matches and the runner falls back to polling.
`Media.settle/3` and the runner's `close!/4` can both settle one reservation.
Also, no living requirement states map behaviour. `agents/FR-461` and `agents/FR-480` are
cited in code, but have no heading under `openspec/specs/`.

## Goals / Non-Goals

**Goals:** a batch of slow jobs with per-item settlement and per-item failure, proven with
a fake provider.

**Non-Goals:** see `proposal.md`.

## Decisions

- **Reserved together, settled apart.** The items' estimates are summed at dispatch and
  taken in one `Budget.reserve`, and each item's stage holds its share. Alternative: reserve
  per item as it starts. Rejected on two grounds. A person who starts a batch of ten with
  money for six would get six clips and a parked run, where a refusal up front costs them
  nothing. And a child parked mid-map is a new state, with its own resume path, that the
  join has to read. Reserving up front removes that state. The cost is holding more of the
  budget while a long batch runs, which is the true exposure.
- **A stage row per item at dispatch, when an estimate exists.** A share needs a row to live
  on, and the lease reclaim in `metering/FR-034/S3` works per row. `run_child/3` adopts the
  open row. A map bounded by `max` makes this write bounded. Alternative: hold the total on
  the map's row and derive shares. Rejected, because a lapse could then not settle one item.
- **One path for a job, parameterised by what ends it.** `check_job/3` ends in a `finish`
  function chosen by `ctx.item`, which is `join` for an item and `settled!` otherwise. `submitted/5`
  does the same for the run's state. No second polling loop exists.
- **The run's state follows the open work.** The run is `waiting` when every open item is an
  open job, and `running` otherwise. It is computed under the join's lock on the map stage, so
  two items ending together cannot leave it wrong. `wake!` runs when a check finds work to do.
- **Failure is a recorded stage, not a new table.** A failed item's stage is finished with its
  outcome and a reason, so `children/3` counts it and the join needs no second counter.
  `joined/5` splits children by outcome. The failures land beside results in the map's output
  and are read through `state["failed"][map]`, because `result_of(:map, …)` returns the bare
  results list that existing flows read. Under the default the existing `failed/3` path runs.
- **Asks skip failed items.** `standings/3` treats a failed child like a skipped one, so a
  person is not asked to approve a clip that does not exist.
- **Signals name the job.** `Media.signal/1` moves to the runner's shape, `%{"job_ref", "result",
  "cost_usd"}`, and the lookup stays per ref. The signal is consumed once, and a repeat finds a
  finished stage and returns `:ok` from `dispatch/2`.
- **The runner owns settlement inside a flow.** When a job runs under a stage, only `close!/4` and
  `release!/2` settle. `Media.settle/3` stays for jobs with no stage. `Media.request/3` skips its own
  `reserve/2` when the step's estimate already reserved, so a step that estimates does not reserve
  twice. Task 3.2 proves which path holds today before changing it.
- **Order with `reserve-against-the-credit-balance`.** Both extend the reservation path. This change
  makes the map's sum go through one function, and that change makes the function also hold credits.
  Either lands first, and the second rebases on one call site.
- **One assumption.** `on_item_failure` is declared on the map, not on the item's step. The join owns
  the decision, and one option covers the only two behaviours anyone asked for.

## Reuse record

- `Budget.reserve/3`, `Budget.settle/4`, `park/2`: reused unchanged. The atomic check in `FitBudget`
  serialises the sum as one reservation.
- `check_job/3`, `job_result/4`, `cancel_job/3`, `Stage` fields `job_ref`, `deadline_at`, `wake_at`:
  reused for items.
- `join/4` with its `FOR UPDATE`: reused as the one place that decides a map's end.
- `Flow.Step` callbacks `estimate`, `status`, `cancel`: reused. No new callback.
- `LagrangeMedia.Providers.Fake` with `complete/1`, and the test kit's `signal/3`: reused as the
  scenarios' provider and driver.
- A child run per item through `start_child`: considered. Rejected as heavy, because each child would
  need its own input, budget and report, and `start_child` passes the parent's input, not the item.

## Enforcement

The join's lock serialises the map's end. The `FitBudget` atomic update refuses a sum that does not
fit, in the database. Stage identity `:one_attempt_per_role` refuses a second row for one attempt.
The scenarios are graded by contract tests with the fake provider, including concurrent completions.

## Risks / Trade-offs

- [A large map reserves its whole sum for hours] → It is the real exposure, and `max` bounds the count.
- [A batch all fails and costs nothing, yet moves on] → The next step reads the failures and tells the
  person. Failing the run would hide which items ran.
- [A worker dies between a job's completion and its settle] → Status is read again on the next check,
  and `close!/4` settles inside the same transaction as the stage's finish.
