## 1. Contract

- [ ] 1.1 Write `contract/async_map_test.exs`, `contract/map_reservation_test.exs` and `contract/map_failure_test.exs`, one test per scenario in `contract.yaml`, tagged `@describetag scenario:`. Verify: `mix openspec.ash.verify run-map-items-as-async-jobs` reports remaining work, not `ungradeable`. Oracle: the verify run's report.

## 2. Jobs in a map

- [ ] 2.1 Let `run_child/3` accept `{:submitted, ref}`, and end `check_job/3` in `join/4` for an item. Delete `:job_in_map`. Verify: `engine/FR-600/S1`, `S2`. Oracle: the fake's job count over time and the results' order.
- [ ] 2.2 Keep the run's state with the open work, under the join's lock. Verify: a test with one running item and one open job reads `running`, then `waiting` once the first ends. Oracle: the run's status.
- [ ] 2.3 Apply deadline and cancellation per item. Verify: `engine/FR-600/S3`, `S4`. Oracle: the fake's cancel record and the stages' outcomes.

## 3. Signals and settlement

- [ ] 3.1 Move `Media.signal/1` to the shape `job_result/4` reads, and make a repeat a no-op. Verify: `engine/FR-600/S5`, and a test that a media completion reaches its stage with no poll elapsed. Oracle: the settle count and the fake clock.
- [ ] 3.2 Prove whether `Media.settle/3` and `close!/4` both settle one reservation, then give settlement one owner under a stage. Verify: a test first shows the double settle or records that none exists, then `engine/FR-601/S2` holds. Oracle: the run's `reserved_usd` and `spent_usd`.

## 4. Reservation

- [ ] 4.1 Sum estimates at dispatch, reserve once, write one open stage per item with its share, and let `run_child/3` adopt it. Verify: `engine/FR-601/S1`, `S2`, `S5`. Oracle: the run's reserved amount and the fake's job count.
- [ ] 4.2 Return a failed item's share and reuse it across attempts. Verify: `engine/FR-601/S3`, `S4`. Oracle: the run's reserved amount.
- [ ] 4.3 Confirm a lapsed item's lease settles at its full share. Verify: a test reclaims a lapsed item stage and sees `metering/FR-034/S3`'s outcome. Oracle: the run's spend. {tier: standard}
  Note (orchestrator, 2026-12-07): the task gate's read_then_filter finding on `packages/lagrange_engine/lib/lagrange/engine/flow/runner/map.ex` is real. Put the condition in the Ash read (a filter or an argument on the read action) instead of filtering the read result in memory; an `ops/seams.exs` entry only when Ash cannot express it, with that reason.

## 5. Failure

- [ ] 5.1 Add `on_item_failure` to the map entity, render it in the atlas, and keep `:fail_run` as the default. Verify: `engine/FR-602/S3`, and the atlas tests pass with a new case. Oracle: the run's terminal cause and the rendered text.
- [ ] 5.2 Record a failed item, split the join's children by outcome, and write failures to the state. Skip failed items in `standings/3`. Verify: `engine/FR-602/S1`, `S2`, `S4`. Oracle: the next step's state. {tier: standard}
  Note (orchestrator, 2026-12-07): the task gate's read_then_filter finding on `packages/lagrange_engine/lib/lagrange/engine/flow/runner/map.ex` is real. Put the condition in the Ash read (a filter or an argument on the read action) instead of filtering the read result in memory; an `ops/seams.exs` entry only when Ash cannot express it, with that reason.

## 6. Docs and gate

- [ ] 6.1 Document the option and async items in the flow DSL's docs and the package's `usage-rules/`. Verify: `mix usage_rules.docs` shows them for the map entity. Oracle: the task's output.
- [ ] 6.2 Run `mix precommit` and `mix openspec.ash.verify run-map-items-as-async-jobs`. Verify: both exit 0. Oracle: the exit codes.
