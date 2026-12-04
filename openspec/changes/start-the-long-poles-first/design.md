## Context

`Gatehouse.Tests.Lanes.affected_lanes/4` builds the items, then sorts them
by `{rank, -recorded_or_predicted, name}` (the `Enum.sort_by` at the end
of the function). The queue runner starts the first item that can start
when a slot frees (`testing/FR-1243`). The rank comes from
`Gatehouse.Tests.Risk.ranks/4`: 0 for a file that failed last or is in the
change, then the reference distance, `:last` without a path. A full run
(a global changed, or HEAD at the base) ranks most files `:last` or at a
large distance, and the long files have no reason to be near.

## Evidence

dev1 `prepush-7ae68a9f.log` (2026-11-17), the `affected` step, 36 items,
"5947 s predicted, about 531 s of wall time on 16 lanes", actual 1573 s:

| tick | running (abridged) |
|---|---|
| 71 s | ops-r0, lagrange_gen, gatehouse-2of6; waiting: ..., ops-rlast-1of2, ..., lagrange_host |
| 433 s | lagrange_gen, gatehouse-3of6 to 6of6; ops-rlast-1of2 still waiting |
| 553 s | gatehouse-5of6, 6of6, ops-rlast-1of2, lagrange_loop-1of3, 2of3 |
| 793 s | gatehouse-6of6, lagrange_kernel, lagrange_host, ... |
| 1153 s | only `tier-gateway_wire-hosting` |

`ops-rlast-1of2` holds `test_kit_build_test.exs` (312 s, the step's
"serial work that bounded the step"); `lagrange_host` holds
`loop_host_prepush_test.exs` (189 s) and `loop_host_checkouts_test.exs`
(151 s). Run `939c62e1` shows the same five files at 327, 283, 226, 139
and 119 s.


Added 2026-11-26 (lane gatespeed2-1126): the train38-1126 prepush on the
gate host (`prepush-train38-1126.log` in the bridge's directory), the
`affected` step, 38 items, "1306 s predicted, about 81 s of wall time on
32 lanes", actual 274 s against a 124 s bound. Its "serial work that
bounded the step" rows, every one a sync module with no fixture:

| seconds | tests | file |
|---|---|---|
| 35 | 3 | `packages/lagrange_loop/test/host_parity_test.exs` (85% of its directory) |
| 33 | 30 | `packages/lagrange_loop/test/lagrange/loop/staging_test.exs` |
| 32 | 13 | `ops/test/gates/static_skip_test.exs` (49% of `ops/test/gates`) |
| 32 | 14 | `ops/test/seed_builds_test.exs` (36% of `ops/test`) |
| 30 | 20 | `packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs` |
| 26 | 4 | `packages/lagrange_loop/test/lagrange/loop/cli_build_lock_test.exs` |
| 24 | 3 | `packages/lagrange_loop/test/lagrange/loop/orchestrator_clients_test.exs` |

The longest item was 81 s and the start overhead of the 38 items summed
to 1997 s, so in this train the poles were not what bounded the wall
time; the overhead was (`count-each-test-items-start-overhead-in-its-plan`).
The same run's `source_rules` reported the sync-module ceilings over
their rows (`hygiene_sync_no_reason 37 > 34` for `lagrange_loop`,
`33 > 32` for `lagrange_engine`, `9 > 6` for `lagrange_hosting`, `3 > 1`
for `lagrange_test_kit`): "reported", not refused, so the sync count
grows past its ratchet. Splitting and async are
`run-the-sync-test-modules-async-and-split-the-long-poles` and
`split-the-last-long-pole-test-files` (both approved).

## Goals / Non-Goals

**Goals:** the longest items start in the first admissions of a step.

**Non-Goals:** those of the proposal; changing an item's content.

## Decisions

**D1. A share of the predicted wall, not a fixed number of seconds.** The
predicted wall is the larger of total over cap and the longest item, the
bound `testing/FR-1243` already prints. An item at half of it or more is
on the critical path whatever the host. A fixed threshold (for example
120 s) would move nothing on a fast host and everything on a slow one.
Alternative considered: Longest Processing Time order for the whole queue,
ignoring ranks. Rejected: ranks buy an early red (`testing/FR-1073`), and
only the few long items need to move.

**D2. Rank 0 keeps the head.** A failed-last or changed file is the most
likely red, and the fail-fast stop of `testing/FR-1123` depends on it
starting at once. Rank-0 items are few and usually short, so the poles
start in the same admission.

**D3. The prediction as it is.** The sort reads the same predicted
milliseconds the cut uses (after `testing/FR-1244` scaling and the
`testing/FR-1303` bound). Load inflation is mostly uniform across a run,
so it keeps the relative order; `record-test-durations-with-the-host-load`
makes the absolute values honest and composes with this change.

**D4. The setting.** `long_pole:` is a float in `Gatehouse.Tests.Settings`
(default 0.5, 0 off), read once per step, so a product can turn it off
without code.

## Risks / Trade-offs

- [A pole predicted long that runs short] -> the cost is one early start of
  a short item: no wall time is lost, only rank order among a few items.
- [Many poles on few lanes delay a near red] -> rank 0 keeps the head (D2);
  near ranks 1 to 2 can wait one pole's length, which a full run already
  pays at its end.

## Reuse record

- `Gatehouse.Tests.Lanes.affected_lanes/4` sort: extended (a key in front),
  not replaced.
- `Gatehouse.Tests.Risk`: reused for ranks, unchanged.
- `Gatehouse.Tests.Prediction`: reused for the predicted times, unchanged.
- `Gatehouse.Tests.Settings`: one key added beside `item_floor:` and
  `merge_floor:`.
- `Gatehouse.Tests.SerialReport`: considered for the pole line; the start
  line in `affected_lanes/4` already prints the plan, so the line goes there.

## Forward review

### Related changes

- `spend-a-gates-wall-time-on-its-idle-cores` (refines its
  `testing/FR-1243` order, does not modify it).
- `run-small-test-items-of-a-directory-in-one-beam` (composes: merged
  items are ordered the same way).
- `bound-the-prepush-plan-and-stop-it-at-the-first-red` (depends on its
  `testing/FR-1303` bound and keeps `testing/FR-1123`).
- `record-test-durations-with-the-host-load` (composes: honest predictions).
- `draft/rules-gates` seat admission: not touched; this change orders the
  queue, admission decides how many start.

### Options

Two-way door: a sort key and a setting; `long_pole: 0` restores today's order.

### Load and time budget

One pass over the items to find the poles: microseconds for under 200
items. Saving ESTIMATED in proposal.md, Metric.

### Complexity

O(n log n) in items, as the existing sort; n is 30 to 100 today.

### Resource bounds

No process, file or memory added.

### Recursion and re-entry

None: the order is computed once per step.

### Failure and degraded mode

With no recorded times every item is predicted from its test count; the
share still applies to those predictions, and a wrong guess only moves an
item.

### Security and tenancy

n/a: no secret, tenant or trust boundary.

### Public interface

New `tests: [long_pole:]` setting; the start line gains a `long poles:`
part. Nothing removed.

### Observability

The start line names the poles; the existing progress ticks show their
start offset; task 3.1 measures it.

### Second and third step

With honest predictions (`record-test-durations-with-the-host-load`), the
same share can split a pole file's tests across items
(`schedule-gate-work-by-measured-cost`, `testing/FR-1220`).

### Grounding

`packages/gatehouse/lib/gatehouse/tests/lanes.ex` (`affected_lanes/4`),
`risk.ex`, `prediction.ex`, `settings.ex`;
`packages/gatehouse/test/gatehouse/tests/step_queue_test.exs` and
`risk_order_test.exs`; dev1 log `prepush-7ae68a9f.log`.

Axonn on the 217 check host (tests-research-1126, axonn report, finding
5): `affected_product` and `affected_platform` share one slot pool
(`with_slot` in `Gatehouse.Tests.Lanes`), and the product's short items
take it first, so the platform's machine-global items start at 541 to
662 s in 8 of 9 runs (hosting-1125d: `[541s] affected_platform running:
none`). pin-1124s, whose product selection was tiny, started them at 61 s.
The cross-step pick (S6, task 2.3) is worth 540 to 600 s there (E).
