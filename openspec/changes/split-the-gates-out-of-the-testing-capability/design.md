## Context

The testing spec is over its byte ceiling by 60 bytes (2026-11-05); the
next archive that touches it fails the bytes check. SCR-001 records the
choice the person makes.

## Decisions

### D1. Split by subject, not by size

A requirement whose subject is a gate step, the step table, a budget or a
cache moves to `gates`; one whose subject is a test, a scenario link, a
fixture or a grade stays. The split is chosen before planning tasks, so
the delta specs are written once.

### D2. Ids do not move

A moved requirement keeps its `testing/FR-n` id; scenario links and
citations stay valid without an edit.

## Reuse record

- `Gatehouse.OpenSpec.SpecBytes` measures both files; no new check.
- `mix gatehouse.openspec.ids` proves no id is lost or duplicated.

## Enforcement

The existing bytes check (`openspec.check`) holds both rows.

## Risks / Trade-offs

- A requirement that spans both subjects stays in testing, so the split
  may leave testing larger than half.

## Open Questions

- The person answers SCR-001 before this draft is planned.
