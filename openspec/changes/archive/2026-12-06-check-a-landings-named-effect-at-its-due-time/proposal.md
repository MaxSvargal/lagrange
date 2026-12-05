## Why

The orchestrator skill says a landed optimization is not done until its number moved: name the expected number when it is queued and a check time about 2 h after landing, and when it is missed find why (orchestrator skill, "Delivery and effect", item 2). That check lives only in the orchestrator's plan file on its own machine: 24 of the 469 rows of the input plan-items.tsv are of kind `check` or `measure` (for example `pgweightcheck`, `p1127-gatecheck`, `p1127-rsmem2peak`, `lgtraindetach`, `pindriftcheck`, `load64b`), each with its expected figure written as prose, and the orchestrator measured each by hand. A new session does not know them.

Approved `declare-the-metric-a-change-moves` (`verification/FR-1380`) makes a new draft name its metric (`metric: NAME lower|higher` in `.openspec.yaml`), and approved `print-the-delivery-vitals-and-alert-on-thresholds` (`verification/FR-1378`) computes fixed delivery figures. Neither records an expected value at landing, nor checks it after. The after-landing hook (`packages/lagrange_loop/lib/lagrange/loop/after_landing.ex:3`) runs commands when the base moves but judges no figure.

## Evidence

- plan-items.tsv: 19 rows of kind `check` and 5 of kind `measure`, each due a fixed time after a landing or a converge; 21 of them `done` by a hand measurement, 3 open.
- decisions-tail.tsv: 29 lines name an expected figure or a measure (for example `2026-11-27T13:10Z load64`, "Next measure 14:00Z"; `2026-11-28T03:18:37Z rs137chk+ceil88chk`, "both hotfixes verified in effect").
- `.openspec.yaml` of 17 open changes already carries a `metric:` line (`grep -l '^metric:' openspec/changes/*/.openspec.yaml`), with no target value and no reader.

## What Changes

- **`coding-loop/FR-1625`: a change may name its expected effect and when to check it.** `.openspec.yaml` takes `effect: {metric: NAME, op: "<"|"<="|">"|">=", value: N, after: "2h", source: SOURCE}`, where SOURCE is `vitals:FIGURE` (a figure of `verification/FR-1378`), `land_log:FIGURE` (a land-log figure such as train minutes), or `command:NAME` (a read-only command the host profile declares under `effect_commands:`). `openspec.check` reports an `effect` whose metric differs from the change's `metric:` line or whose source is not declared.
- **`coding-loop/FR-1626`: the watch checks each landed change's effect at its due time and names a miss.** When a change with an `effect` lands, the watch records an `effect` plan entry due `after` past the landing. At the first tick at or after the due time it reads the source and writes one `effect` row (`met`, `missed` with the value read, or `unmeasured` with the reason). `missed` and `unmeasured` open one inbox item `effect:CHANGE` for the orchestrator with the expected and read values; `met` closes the entry.

## Non-Goals

- Whether a host runs the landed code: approved `keep-each-hosts-platform-pin-at-main` (`deployment/FR-1601` to `FR-1604`) names a pin lag and drifted gate scripts.
- Tightening or loosening targets: `mix gatehouse.metrics --write` and `--raise` stay as they are.
- Deciding what to do about a miss: the orchestrator or the steward's grants.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1625` and `coding-loop/FR-1626`.

## Metric

- `effect_checks_kept_by_hand`: effect checks that exist only as orchestrator plan rows: 24 on 2026-11-28 (plan-items.tsv kinds `check` and `measure`). Target 0 for changes landed after this one.

## Impact

- Package `gatehouse_openspec`: the `effect:` key in the change metadata reader and one `openspec.check` row; tests in `packages/gatehouse_openspec/test/gatehouse/open_spec/effect_test.exs`.
- Package `lagrange_loop`: the watch's due check beside `packages/lagrange_loop/lib/lagrange/loop/after_landing.ex`, the `effect` row and item, the host profile's `effect_commands:`; tests in `packages/lagrange_loop/test/lagrange/loop/effect_check_test.exs`.

## Consumers

- The watch on 130: `packages/lagrange_loop/lib/lagrange/loop/after_landing.ex` already runs after each base move; the effect check runs beside it.
- Lanes that write drafts: the draft names its expected effect next to its `metric:` line, instead of a plan row in the orchestrator's file.
- The orchestrator: reads `effect:` items instead of keeping check rows.

Cost: about 3 tasks over two packages; one read per effect at its due time.
Escape hatch: a change without `effect:` is never checked; a source that cannot be read gives `unmeasured`, never a red gate.
