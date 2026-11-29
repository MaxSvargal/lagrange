## Why

A change says why it matters in prose: some proposals have a `## Metric`
section, many do not, and none states the metric in a form a tool can
read. The owner asked on 2026-11-20 that every change declare the metric
it moves, with its name and direction, and that approval refuse a new
draft without it; approval reads no such line today
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:151`). Without the line, the loop cannot rank changes by what
they move, and nobody can tell afterwards whether a landed change moved
its number.

## What Changes

- **A metric line** (`verification/FR-1380`). `.openspec.yaml` gets
  `metric: NAME lower|higher`. A new check in `mix gatehouse.openspec.check`
  fails on a draft created on or after `openspec: [metric_from:]` without a
  valid line, and `mix gatehouse.openspec.approve` refuses it with
  `approve.no_metric`.
- `metric_from: "2026-11-21"` in `.gatehouse.exs`: the 21 open drafts
  created before it keep their prose and are not judged.

## Non-Goals

- Reading or recording the metric's values: the metrics catalog, targets
  and event journal stay with their own changes.
- Checking that NAME exists in a catalog; the line is a declaration.
- Rewriting existing `## Metric` sections or older drafts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: ADDED `verification/FR-1380`.

## Impact

- gatehouse_openspec: a new check `Gatehouse.OpenSpec.MetricLine`
  registered in `Gatehouse.OpenSpec.checks/0`; `Gatehouse.OpenSpec.Approve`
  refuses with `approve.no_metric`; the `metric_from` setting.
- lagrange_ops: the check registered in `ops/lib/gates.ex`.
- The `openspec-propose` skill names the line.

## Metric

- New drafts without a machine-readable metric: 21 of 21 open drafts on
  2026-11-20 have no `metric:` line; target 0 of those created from
  2026-11-21, read by the check itself.
