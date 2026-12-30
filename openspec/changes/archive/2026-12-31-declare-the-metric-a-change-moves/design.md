## Context

See proposal.md, Why. `Gatehouse.OpenSpec.Metadata` parses
`.openspec.yaml`; drafts are judged by checks such as
`Gatehouse.OpenSpec.Consumers` that filter on `status: draft`.
`Gatehouse.OpenSpec.Approve.refusal/6` refuses a draft by a rule name
before it touches any file.

## Goals / Non-Goals

**Goals:** one machine-readable line per new change, enforced at the check
and at approval.

**Non-Goals:** reading metric values, a catalog of names.

## Decisions

### D1. One line in `.openspec.yaml`

`metric: NAME DIRECTION` sits beside `stream:` and `blast_radius:`, where
every tool already reads change metadata. Alternative: a parsed line in
the proposal's `## Metric` section. Rejected: prose sections vary, and the
loop reads `.openspec.yaml` without parsing markdown. The directions are
`lower` and `higher`, the words the metric targets already use.

### D2. A cutoff date, not a migration

`openspec: [metric_from: DATE]` judges drafts created on or after DATE.
The 21 older drafts keep their prose; when they are approved they are not
judged. Alternative: write a line into every draft. Rejected: the right
metric of an old draft is its author's call, and a guessed line is worse
than none.

### D3. The check and the approval share one function

`Gatehouse.OpenSpec.MetricLine.problem(change, settings)` returns nil or
a message. The check maps it to a finding; `Approve.refusal/6` maps it to
`{"approve.no_metric", message}` after the validity test.

## Reuse record

- `Gatehouse.OpenSpec.Metadata.text/2`: reads `metric`, `status`,
  `created`.
- `Gatehouse.OpenSpec.Consumers`: the shape of a draft-only check.
- `Gatehouse.OpenSpec.Approve.refusal/6`: the refusal chain.
- `Gatehouse.OpenSpec.Metrics.Targets`: the direction words; not adopted
  as code, it reads metric targets, not change metadata.

## Risks / Trade-offs

- [Authors pick vague names] → the name is free; the proposal's Metric
  section still explains it, and the check judges only form.

## Forward review

### Related changes

`mix gatehouse.openspec.related` finds no change that declares a metric
per change. `observability/FR-002` derives metric names from their
declarations in code; this line names a metric, does not declare one,
and touches no file of the metrics changes. `approve-small-work-by-a-standing-rule` and
`approve-a-tooling-draft-by-a-fixed-rule` approve through
`Approve.refusal/6`, so they inherit the refusal.

### Options

Two-way door: a metadata key and a dated check; dropping the setting turns
it off.

### Load and time budget

One metadata read per draft, already loaded by the tree; under 1 ms per
change.

### Complexity

Linear in open changes (about 390).

### Resource bounds

None started.

### Recursion and re-entry

n/a: a pure read of the tree; nothing it calls runs it again.

### Failure and degraded mode

A malformed `metric_from` date is one finding naming the setting; the
check judges nothing else until it is fixed.

### Security and tenancy

n/a: reads repository metadata only.

### Public interface

New: `metric:` key, `openspec: [metric_from:]`, rule `approve.no_metric`,
check `Gatehouse.OpenSpec.MetricLine`.

### Observability

The check's findings; the count of new drafts without a line is 0 by
construction once the check is in the gates.

### Second and third step

The watch can rank approved changes by declared metric, and a landing can
compare the metric before and after.
