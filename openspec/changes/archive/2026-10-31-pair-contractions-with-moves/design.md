## Context

The design is axonn's `openspec/changes/pair-contractions-with-moves/design.md`;
this change is its Lagrange half. Only what that design left open is here.

## Decisions

- **Every named module is checked before any runs.** Axonn's design checks each
  in the loop. A contraction naming a good move and a missing one would run the
  first, then refuse. Checking the list first refuses with nothing moved, and
  still before the contraction, which is what FR-090/S4 asks.
- **The check runs after the migrations before the contraction**, as axonn's
  design says, not before the whole pass: those migrations are expansions, and
  applying them harms nothing.
- **Tests carry both tags.** Axonn's task 1.2 asks for `criterion:`; Lagrange's
  scenario linker reads `scenario:` and `subject:`
  (`docs/agents/testing-evidence.md`), so a test keyed for FR-089 or FR-090
  carries `criterion:` and `scenario:`.
- **FR-090/S3 stays unlinked here.** The migration gate is axonn's
  `apps/axonn/dev/mix_tasks/migrations.check.ex`, graded by its
  `migrations_check_test.exs`; Lagrange has no such task. The requirement crosses
  whole so the two repositories hold one text, and S3 takes a row in
  `ops/baselines/unlinked_scenarios.baseline`.
