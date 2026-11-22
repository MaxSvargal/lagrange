## Context

An SCR's number is written by its author from what the worktree shows;
the runner lists the worktree's `scr/*.md` only
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2701`), so two runs
of one change in two slots give two SCRs one number. Requirement ids
had the same fault and now have `mix gatehouse.openspec.id_next` over
`Gatehouse.OpenSpec.IdReservations`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex:60`,
`verification/FR-1105`) and `IdClaims` (`verification/FR-1158`), and
`mix gatehouse.openspec.renumber` moves a draft's colliding ids
(`verification/FR-1382`).

## Goals / Non-Goals

**Goals:** an SCR number is unique in its change across worktrees and
clones; a duplicate on a tree is a red check; a landing repairs an
undecided collision.

**Non-Goals:** the template's sections; who decides; SCRs already on
the base.

## Decisions

- **D1. Reuse the id allocator with a second key kind.** The
  reservation rows and the remote claims take `scr:CHANGE:NNN` beside
  requirement ids; `IdReservations.reserve/3` already takes the
  allocation as a function, so `Gatehouse.OpenSpec.ScrNumber` supplies
  one that reads the base's and the claims' SCR numbers. *Alternative:*
  a separate counter file. Rejected: a second lock and a second remote
  protocol for the same race.
- **D2. Base, claims and reservations, highest plus one.** Gaps are not
  reused, so a number once cited in an ask never comes back to mean
  another SCR.
- **D3. The check reads the tree, not the remote.** `scr numbers` is a
  pure step over the files, so it runs offline in every gate.
- **D4. Landing renumbers through the same task.** `Land` runs
  `Renumber` for SCRs on the branch before the merge and commits the
  moves on the branch; a decided SCR (`verification/FR-1135`, read by
  `Gatehouse.OpenSpec.Scr.accepted?/1` and `ScrStatus`) is never moved,
  since a decision may cite its number outside the repository.
- **D5. RESHER's present duplicate is fixed by hand.** The decision of
  2026-11-22; this change's check then holds the line.

## Risks / Trade-offs

- [The remote is unreachable] -> a local-only number, said in the
  output; the landing rule repairs a later collision.
- [A rewrite of `SCR 016` hits an unrelated mention] -> only the
  branch's diff and the change's own files are rewritten, and each move
  is printed.

## Migration Plan

After landing, the check runs on every tree; RESHER's change 11 is
fixed by hand before (decision). Rollback: revert; SCR files are
unchanged.

## Open Questions

None; the question was decided on 2026-11-22 (proposal, Decisions).

## Reuse record

- `Gatehouse.OpenSpec.IdReservations.reserve/3`, `live/2`, `branch/1`
  (`verification/FR-1105`).
- `Gatehouse.OpenSpec.IdClaims.list/3`, `infos/3`, `remote/1`
  (`verification/FR-1158`).
- `Gatehouse.OpenSpec.Renumber.change/3` and its rewrite of the
  branch's diff (`verification/FR-1382`).
- `Gatehouse.OpenSpec.Scr.accepted?/1` and `Gatehouse.OpenSpec.ScrStatus`
  for a decided SCR; the template `priv/openspec/templates/scr.md`.
- `Lagrange.Loop.Land` for the landing step; the runner's SCR prompt.

## Forward review

### Related changes

- `claim-requirement-ids-when-a-change-is-drafted`: `verification/FR-1382`,
  the renumber task extended here.

### Options

None new. Two-way door.

### Load and time budget

One reservation and one remote claim per new SCR; one directory read per
change in the check; one renumber pass per landing.

### Complexity

O(SCR files of the change) per call.

### Resource bounds

Reservations expire as id reservations do.

### Recursion and re-entry

A renumber that collides again takes the next number; the lock makes
two landings serial.

### Failure and degraded mode

No remote: a local number and a printed warning. A decided collision:
the landing refuses with both paths.

### Security and tenancy

n/a; the claims use the remote the id claims use.

### Public interface

`mix gatehouse.openspec.scr_new CHANGE SLUG`, the `scr numbers` check
step, SCR moves in `renumber`. Compatible.

### Observability

Each allocation prints its path; each move prints old and new numbers;
the check names both files.

### Second and third step

Person files under `person/NNN-...` share the shape and can take the
same allocator when a collision is seen there.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2701`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex:60`,
`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.renumber.ex:1`.
