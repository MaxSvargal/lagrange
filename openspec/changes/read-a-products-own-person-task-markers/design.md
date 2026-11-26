## Context

`Lagrange.Loop.Tasks` gives a task the reason `attended: a person does this
task, not the unattended loop` when its markers hold `person` or its text
holds `(attended`; the runner then never hands it to a coder.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, lane rspark-1125 report
(`~dev1/lanes/rspark-1125.md`, section 1, read as dev2 through
`sudo -n -u dev1 cat`) and the loop database read only, lane
loopaudit-1125 catalogue row C6:

- RESHER stream `core` breaker hold placed by `loop` 2026-11-24 05:21:29
  UTC, `parks 0.9 of its last 10 tasks, over park_ceiling 0.3`, still open
  at 09:00 UTC on 2026-11-25 (1645 min).
- Of the last 10 core parks: 208 2.4 (run 1333bdcc, `refused` for gaming,
  test_integrity) and 226 2.2 (run 54356450, `waiting`) are tasks marked
  `ČELOVEK-KOMMIT` (transliterated) in RESHER's `tasks.md`.
- In 7 days every `stream:*` breaker hold, 23 of them, was lifted by the
  orchestrator or a person; Lagrange breaker holds stood 16896 min and
  RESHER's 5590 min in the window.

## Decisions

### D1 Literal markers, not patterns

A product lists the exact text it writes; a literal cannot match more than
it says, and the setting stays readable.

### D2 One reading for the loop and the migration

The loop treats the marker as attended now; the migration lets the
product move to `{person: person/<file>}` when it chooses.

## Risks / Trade-offs

- None beyond a product listing a marker that also appears in task prose;
  it then makes that task attended, which errs toward a person.
