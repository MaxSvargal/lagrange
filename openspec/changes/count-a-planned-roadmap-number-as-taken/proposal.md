## Why

A product that numbers its changes plans some of them as rows of its roadmap before a directory exists. On 2026-11-25 a lane drafted RESHER change `233-extract-ledger-engine-into-a-package` while row 192 of `resher@5dd4105c:docs/roadmap.md` already planned `233-record-service-billing-parity-goldens`, and an accepted SCR then cited 233 for the extraction. `mix gatehouse.openspec.ids` answered 0 collisions: `Gatehouse.OpenSpec.Ids.collisions/1` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex:109`) reads requirement ids only, never a change's number. Nothing allocates a change number either: `mix gatehouse.openspec.id_next` takes a capability (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.id_next.ex:24`), so an author picks the next number the worktree shows.

## What Changes

- **The ids check reads change numbers (`verification/FR-1413`).** `mix gatehouse.openspec.ids` and the `openspec.ids.check` step fail when one number is held by two names among the open change directories, the archived changes and the rows of the product's roadmap. A row whose name is an open or archived change is that change, not a second holder.
- **`mix gatehouse.openspec.id_next --change` (`verification/FR-1414`)** answers the next free change number above every directory, archived change, planned roadmap row, base branch entry, reservation and remote claim, and reserves it as it reserves a requirement id.

## Non-Goals

- Renumbering a collision: the finding names both holders and a person picks which one moves, since an approved number may be cited outside the repository.
- Numbering the changes of a product that names them without a number (Lagrange itself).
- Checking any other column of a roadmap, or committing a derived one (`verification/FR-1011`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: adds `verification/FR-1413` and `verification/FR-1414`.

## Metric

- Change numbers held by two names on one RESHER tree: 2 at `resher@5dd4105c` (231 and 233; MEASURED 2026-11-25, see the design's Evidence). Target 0 on the base after landing.

## Impact

- `gatehouse_openspec`: a new `Gatehouse.OpenSpec.ChangeNumbers`, a sixth shape in `Gatehouse.OpenSpec.Ids`, the `--change` mode of `mix gatehouse.openspec.id_next`, `change/NNN` keys in `Gatehouse.OpenSpec.IdReservations` and `Gatehouse.OpenSpec.IdClaims`, and the `roadmap:` key in the `openspec:` section (`docs/roadmap.md` by default).
- RESHER: its tree is red until 231 and 233 each have one holder. 233 is prepared as a person patch of lane scr47b-1125; 231 is named in that lane's report.
