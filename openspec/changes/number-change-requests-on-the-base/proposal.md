## Why

Two agents writing a Spec Change Request for one change at the same time give it the same number, because each takes the next number its own worktree shows (the runner only lists the SCR files of its worktree, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2701`). RESHER change 11 (`11-create-item-catalog-and-spreadsheet-import`) has two different SCRs both numbered 016 (MEASURED 2026-11-22 on dev1). An SCR is cited by its number in asks, answers, `Covers:` lines and commit messages, so two files with one number make a decision on one of them ambiguous to the person and to `Gatehouse.OpenSpec.Scr` (`verification/FR-1135`).

## Evidence

- 2026-11-22, dev1: RESHER change 11 holds two SCR files numbered 016 with different subjects, written by two runs of the change in different slots; the base held SCRs 001 to 015 when both started.
- Nothing allocates an SCR number: the template (`packages/gatehouse_openspec/priv/openspec/templates/scr.md`) leaves it to the author, and the runner only lists the `scr/*.md` files a worktree holds (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2701`).
- Requirement ids had the same fault and have an allocator: `mix gatehouse.openspec.id_next` reserves ids under a lock shared by every worktree of a clone and claims them on the shared remote (`Gatehouse.OpenSpec.IdReservations`, `verification/FR-1105`; `Gatehouse.OpenSpec.IdClaims`, `verification/FR-1158`).

## What Changes

- **`mix gatehouse.openspec.scr_new CHANGE SLUG`** (`verification/FR-1391`) writes `openspec/changes/CHANGE/scr/NNN-SLUG.md` from the template with the next number free on the base, in every open branch's claim and in the local reservations, taken through the same reservation file and remote claims as `id_next`. The SCR instructions of the schema and the loop's prompts tell the author to use it.
- **`openspec.check` names a duplicate** (`verification/FR-1392`). Two SCR files of one change with one number fail the check, naming both files and the command below.
- **A landing renumbers a colliding SCR** (`verification/FR-1393`). When a branch's new SCR takes a number the base already holds for that change, the landing moves the branch's file to the next free number and rewrites its references in the branch's diff (the change's files, asks recorded with it, `Covers:` lines), as `mix gatehouse.openspec.renumber` does for requirement ids (`verification/FR-1382`), and says so in the landing's output. An SCR already decided is never renumbered; a collision with one refuses the landing with both paths.

## Non-Goals

- Changing the SCR template's sections or who decides an SCR.
- Renumbering SCRs already on the base.

## Capabilities

### Modified Capabilities

- `spec-process`: `verification/FR-1391` to `FR-1393`, an SCR number is allocated once per change, checked, and repaired at landing.

## Decisions

Each answer below is the orchestrator's pick under the person's standing grant 13, 2026-11-22.

- **RESHER renumbers the newer SCR 016 of change 11 by hand now.** The product's orchestrator moves the newer file to the next free number and rewrites its references in one commit; this change covers every later collision and does not wait for that one.

## Metric

- Changes with two SCR files of one number: 1 in RESHER on 2026-11-22 (change 11, two SCRs 016; MEASURED 2026-11-22). Target 0 on the base after landing; `openspec.check` red on any.

## Impact

- `gatehouse_openspec`: a new `mix gatehouse.openspec.scr_new` task and `Gatehouse.OpenSpec.ScrNumber` over `Gatehouse.OpenSpec.IdReservations` and `IdClaims`, the duplicate step of `openspec.check`, SCR moves in `Gatehouse.OpenSpec.Renumber`, the template `priv/openspec/templates/scr.md` and the schema's SCR instruction.
- `lagrange_loop`: the runner's SCR prompt names the task, and `Lagrange.Loop.Land` runs the SCR renumbering before it merges a branch.
