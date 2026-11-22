## Why

Two agents writing a Spec Change Request for one change at the same time give it the same number, because each takes the next number its own worktree shows (the runner only lists the SCR files of its worktree, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2701`). RESHER change 11 (`11-create-item-catalog-and-spreadsheet-import`) has two different SCRs both numbered 016 (MEASURED 2026-11-22 on dev1). An SCR is cited by its number in asks, answers, `Covers:` lines and commit messages, so two files with one number make a decision on one of them ambiguous to the person and to `Gatehouse.OpenSpec.Scr` (`verification/FR-1135`).

## Evidence

- 2026-11-22, dev1: RESHER change 11 holds two SCR files numbered 016 with different subjects, written by two runs of the change in different slots; the base held SCRs 001 to 015 when both started.
- Nothing allocates an SCR number: the template (`packages/gatehouse_openspec/priv/openspec/templates/scr.md`) leaves it to the author, and the runner only lists the `scr/*.md` files a worktree holds (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2701`).
- Requirement ids had the same fault and have an allocator: `mix gatehouse.openspec.id_next` reserves ids under a lock shared by every worktree of a clone and claims them on the shared remote (`Gatehouse.OpenSpec.IdReservations`, `verification/FR-1105`; `Gatehouse.OpenSpec.IdClaims`, `verification/FR-1158`).

## What Changes

- **`mix gatehouse.openspec.scr_new CHANGE SLUG`** writes `openspec/changes/CHANGE/scr/NNN-SLUG.md` from the template with the next number free on the base, in every open branch's claim and in the local reservations, taken through the same reservation file and remote claims as `id_next`. The SCR instructions of the schema and the loop's prompts tell the author to use it.
- **`openspec.check` names a duplicate.** Two SCR files of one change with one number fail the check, naming both files and the command below.
- **A landing renumbers a colliding SCR.** When a branch's new SCR takes a number the base already holds for that change, the landing moves the branch's file to the next free number and rewrites its references in the branch's diff (the change's files, asks recorded with it, `Covers:` lines), as `mix gatehouse.openspec.renumber` does for requirement ids (`verification/FR-1382`), and says so in the landing's output. An SCR already decided is never renumbered; a collision with one refuses the landing with both paths.

## Non-Goals

- Changing the SCR template's sections or who decides an SCR.
- Renumbering SCRs already on the base.

## Capabilities

### Modified Capabilities

- `spec-process`: an SCR number is allocated once per change, checked, and repaired at landing.

## Open questions for the person

- RESHER change 11's two SCRs 016: renumber the newer one to 017 by hand now, or wait for the landing rule? Assumed: the product renumbers the newer one by hand now; this change covers the next one.

## Impact

`packages/gatehouse_openspec` (a new `scr_new` task, `Gatehouse.OpenSpec.IdReservations` and `IdClaims` reused, `openspec.check`, the landing's renumbering, the schema's SCR instruction), `packages/lagrange_loop` (the runner's SCR prompt).

## Consumers

- RESHER's loop on dev1, whose change 11 got two SCRs 016 on 2026-11-22: each new SCR takes its own number (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`).
  Cost: one reservation per SCR, as for a requirement id.
  Escape hatch: write the file by hand; the check and the landing still catch a collision.
- Axonn's loop on host 217, same template: the same (`packages/gatehouse_openspec/priv/openspec/templates/scr.md`).
  Cost: the same.
  Escape hatch: the same.
