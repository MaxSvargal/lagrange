## Context

`Gatehouse.OpenSpec.Ids.collisions/1`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex:109`) takes
the requirement headings of specs and deltas. A change's number is only
the start of its directory name, which no check reads, and a roadmap row
is prose to every check: `Gatehouse.OpenSpec.Roadmap` derives a roadmap
from metadata (`verification/FR-1011`) and reads no committed one.

## Evidence

- `resher@5dd4105c:docs/roadmap.md:192` plans
  `233-record-service-billing-parity-goldens`; the same tree holds the open
  draft `233-extract-ledger-engine-into-a-package`, added in
  `resher@5e996048` on 2026-11-25. SCR-052 of RESHER change 17, accepted,
  cites 233 for the extraction.
- The same tree holds a second case: `resher@5dd4105c:docs/roadmap.md:190`
  plans `231-record-stock-count-parity-goldens`, and
  `231-let-the-system-actor-read-declared-resources` is an open draft.
- MEASURED 2026-11-25 at `resher@5dd4105c` on dev1 with a script over the
  tree: 226 change names (open and archived), 202 roadmap rows with a
  numbered name, 2 numbers with more than one name (231 and 233), 3 planned
  rows with no directory (231, 232, 233), so 199 rows matched a directory
  by name and would not be reported.
- `mix gatehouse.openspec.ids` on that tree: `id collisions: 0` (lane
  scr4753-1125, report of 2026-11-25).
- The branch `lane/kitpin-1125` of RESHER (`resher@6d726ed4`) holds
  `232-teach-the-schema-the-kit-test-format` while row 191 plans 232, so the
  third planned row meets the same fault when that branch lands.
- No open change covers it: `mix gatehouse.openspec.related "change number
  roadmap planned row reserved"` names `number-change-requests-on-the-base`
  first, which allocates the numbers of SCR files inside one change, and
  no change that reads the number of a change.

## Goals / Non-Goals

**Goals:** a number planned in a roadmap row or held by a directory is
never given to a second change unseen; an author has one command for the
next number.

**Non-Goals:** renumbering; unnumbered products; the roadmap's other
columns.

## Decisions

- **D1. One reader of holders.** `Gatehouse.OpenSpec.ChangeNumbers` returns
  each number with its holders from `Tree.entries`, `ArchiveIndex.changes/1`
  and the roadmap file. `Ids` and `id_next` both read it. *Alternative:* a
  separate `change numbers` step. Rejected: the author looks for a taken
  number in the ids check, and the report that missed 233 ran it.
- **D2. Holders are compared by name.** A row with the name of an open or
  archived change is that change. Any other name under the number is a
  second holder. *Alternative:* compare by number and a planned state read
  from prose ("not written yet"). Rejected: prose drifts.
- **D3. Only the first cell in backticks.** A row's other cells cite
  numbers of dependencies (`107, 74, 148`); reading them would report every
  dependency as a holder.
- **D4. `roadmap:` with a default.** `docs/roadmap.md` when the key is
  unset; a product with another path names it, `nil` reads none.
- **D5. Reservations reuse the id file and refs.** The key is `change/NNN`:
  a ref may not hold a colon, and `refs/ids/change/234` is a valid ref.
  `IdReservations.number/1` learns the key, so a reservation ends when the
  base holds the number.
- **D6. Highest plus one.** A gap is not reused, as for requirement ids: a
  number may be cited outside the repository.

## Risks / Trade-offs

- [A product's tree turns red on landing] -> RESHER has two collisions at
  the cited commit; they are settled before its pin moves.
- [A renamed change leaves its row under the old name] -> it is reported,
  and the row is corrected; that is the drift the check is for.
- [Two drafts on two branches take one number by hand] -> the second to
  land is refused by the tree check; `--change` avoids it.

## Migration Plan

RESHER settles 231 and 233, then raises its Lagrange pin. Lagrange has no
numbered change and no `docs/roadmap.md`. Rollback: revert; nothing is
stored beyond reservation rows, which expire.

## Open Questions

None.

## Reuse record

- `Gatehouse.OpenSpec.Tree`, `ArchiveIndex.changes/1`, `Ids` findings.
- `Gatehouse.OpenSpec.IdReservations.reserve/3` (`verification/FR-1105`)
  and `IdClaims` (`verification/FR-1158`).

## Forward review

### Related changes

- `scope-an-id-collision-to-the-changes-that-made-it`: its base notes apply
  to the new shape when it lands first; the claimants are the directories
  and the roadmap file.
- `number-change-requests-on-the-base`: the same reservation file with a
  second key kind; its key `scr:CHANGE:NNN` holds a colon, which a ref may
  not, so whichever lands second follows the other's key form.

### Options

None open. Two-way door.

### Load and time budget

One read of the roadmap file per check; one listing of claims per
allocation, as `id_next` does today.

### Complexity

O(change directories + roadmap lines).

### Resource bounds

Reservation rows expire as id reservations do.

### Recursion and re-entry

None.

### Failure and degraded mode

No remote: a number reserved in the clone only, said on stderr. A roadmap
file that is missing holds no row; one that cannot be read is a finding.

### Security and tenancy

n/a.

### Public interface

`mix gatehouse.openspec.id_next --change [--peek]`, one more shape in the
ids findings, the `roadmap:` setting. Compatible.

### Observability

The finding names every holder with path and line.

### Second and third step

`mix gatehouse.openspec.renumber` could move a draft's number when a
second hand renumbering is seen.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex:109`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_next.ex:51`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex:165`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_index.ex:82`,
`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.ids.ex:17`.
