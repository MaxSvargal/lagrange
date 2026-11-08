## Why

Requirement ids still collide. On 2026-11-08 two local lanes both
declared `deployment/FR-257`; commit `91693723c` renumbered one.
`reserve-requirement-ids-for-each-lane` (`verification/FR-1105`) closed
the case of worktrees of one clone, and three causes stay open:

1. Reservations live in `<git-common-dir>/gatehouse/ids.tsv`. The loop
   clone on the server and each Mac clone have their own file and never
   see each other's rows.
2. Only the orchestrator and reviewer skills name `id_next`. The lane
   protocol, which every role prompt names (`Follow
   lagrange-lane-protocol`), does not, so lanes and the loop pick ids by
   hand.
3. Nothing fails when a branch declares a new id that no reservation
   covers, so a hand-picked id reaches the merge unnoticed.

## What Changes

- `id_next` also claims each id on the shared remote with an atomic ref
  create, `refs/ids/<capability>/<FR-n>`, and skips ids another clone
  claimed. `ids.tsv` stays as the local cache (`verification/FR-1158`).
- `id_next --claim ID...` claims ids a lane already chose by hand.
- `lagrange-lane-protocol` tells every role to run `id_next` before it
  writes a new id and to claim a hand-picked one
  (`verification/FR-1159`).
- A `precommit` step flags a new id the branch declares and nobody
  reserved, and names the fix command (`verification/FR-1160`).

## Non-Goals

- Renumbering at the trial merge (`hand-back-a-lane-after-a-trial-merge`)
  and the `ids` check (`verification/FR-070`); both stay the backstop.
- A reservation service, or reservations committed to `main`.
- Refusing a person's work over a reservation gap: an unreachable remote
  degrades to the local file with a warning (the user rule).
- Pushing to GitHub: the claim goes to the one remote the settings name,
  by default the dev-server mirror.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1158`, `FR-1159` and `FR-1160`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.IdReservations` and `IdNext`
  (remote claim), `mix gatehouse.openspec.id_next` (`--claim`),
  `Gatehouse.OpenSpec.UnreservedIds` (new check), the
  `lagrange-lane-protocol` skill.
- `ops/lib/gates.ex`: one `precommit` step.
- `docs/agents/gates.md`: the lines on the remote claim and the check.
- The mirror gains refs under `refs/ids/`; they are never branches and
  never fetched by default.
