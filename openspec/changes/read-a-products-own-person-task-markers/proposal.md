## Why

The loop passes over a task that a person must do only when the task
carries `{person: ...}` or `(attended` (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:111`).
RESHER marks its person-commit tasks with its own Russian marker, written
here in ISO 9 transliteration as `ČELOVEK-KOMMIT` (person commit), which
the loop does not read. On 2026-11-24 the RESHER loop handed two such tasks
to a coder (208 2.4, refused for gaming at 12:13 UTC; 226 2.2, parked
waiting at 12:19 UTC), and both counted as parks of stream `core`, whose
breaker has held it since 2026-11-24 05:21 UTC (MEASURED, design.md
`## Evidence`; lane rspark-1125). Lane rspark found the same marker on 208
1.2, 1.3, 2.2, 2.3 and 3.2, each a future park.

The legacy marker migration (`packages/gatehouse_openspec/lib/gatehouse/open_spec/person_migration/tasks.ex:13`)
knows only Lagrange's own legacy forms.

## What Changes

- **`coding-loop/FR-891`: a product names its own person-task markers.**
  `.gatehouse.exs` `openspec: [person_markers: [...]]` lists literal
  markers; the loop's task reader treats a task carrying one as attended,
  as it treats `{person: ...}`, and `mix gatehouse.needs_person --migrate`
  rewrites it to `{person: person/<file>}`.

## Non-Goals

- Translating RESHER's tasks; the product keeps its marker.
- The dependency order of tasks (`run-a-task-after-the-tasks-it-builds-on`,
  approved).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-891`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/tasks.ex`: `attended/1` reads
  the product's markers.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/person_migration/tasks.ex`:
  the markers as legacy forms.
- Tests: `packages/lagrange_loop/test/lagrange/loop/product_person_marker_test.exs`
  (new).

The apps touched are `lagrange_loop` and `gatehouse_openspec`.

## Consumers

- The RESHER loop on 130.17.17.61, whose person-commit tasks the coder
  takes today, `packages/lagrange_loop/lib/lagrange/loop/tasks.ex`.
  - Cost: one setting per product.
  - Escape hatch: no `person_markers`, as today.

## Metric

| Item | Baseline (MEASURED 2026-11-24) | Target |
|---|---|---|
| Person-commit tasks a RESHER coder took in the core window | 2 of 10 parks | 0 |
