## Context

A new preset step reaches a product with the pin. Of the product's files
none changed, and the step judges all of them.

## Goals / Non-Goals

Goal: the bump is green and new crossings are red. Non-goal: changing what
the step checks.

## Decisions

### 1. Rows, written by the bump (recommended)

The upgrade runs the check and writes a row per named file. The rule holds
at once for everything else, and the list is a file a person can shorten.

Alternative: a grace step that reports and passes until the product has a
`boundary:` section. Rejected: a product that never writes the section is
never checked, and a crossing added during the grace is indistinguishable
from an old one.

Alternative: rows by hand in each product before its bump. Rejected as the
standing answer: it is three commits by hand for this step and again for
the next. It works today and stays the fallback if a bump is needed before
this change lands.

### 2. Once per product

A product whose exemptions file holds a row of this writer's reason is not
written again, so a later bump never hides a new crossing.

### 3. A row is a file

The step reads a row as a path
(`packages/gatehouse/lib/gatehouse/domain_boundaries.ex:26`). A row
therefore also hides a later crossing in the same file. Accepted: the
finding names the file, and a finer key would be a second format in a file
`verification/FR-057` counts by path.

## Evidence

- `packages/gatehouse/lib/gatehouse/preset.ex:5` and `:22`: the step is in
  the product preset's precommit.
- `packages/gatehouse/lib/gatehouse/domain_boundaries.ex:62` to `:71`: the
  two findings of a domain with no boundary and no compiler.
- `packages/gatehouse/lib/gatehouse/domain_boundaries.ex:155`: rows with a
  blank reason are ignored, so a written reason is required.
- `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:385`: where the
  upgrade already runs the new ref's tasks after the pin moved.
- `openspec/changes/archive/2026-12-01-derive-verification-from-declarations/specs/verification/spec.md`,
  `verification/FR-1252`: "An existing crossing SHALL be listed once as an
  opt-out".

## Risks / Trade-offs

- A product that bumps by hand gets no rows. It runs the task, which the
  step's fix names.
