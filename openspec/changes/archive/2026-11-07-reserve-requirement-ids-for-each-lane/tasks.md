## 1. Reservations

- [x] 1.1 Write `verification/FR-1105/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/id_reservation_test.exs` over a fixture repository with linked worktrees made by `git worktree add`; S1 is red on `main`, where both worktrees get `verification/FR-011`. Then add `Gatehouse.OpenSpec.IdReservations` by design D1 and D2, read it in `Gatehouse.OpenSpec.IdNext.next/4`, and add `--peek` to `mix gatehouse.openspec.id_next` by D3. Verify S1 to S4 and the existing `id_next_test.exs`. Oracle: reserving without the lock passes S1, S2 and S4 and fails S3 on a duplicate; ignoring the branch's own rows passes S1 and lets a lane asking twice get one id twice, so S1 also asks twice in `a`; pruning by time instead of by branch passes S1 and fails S2.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex -- `reserve/3` ran its body without `locked/3`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/id_reservation_test.exs:162 -- "eight worktrees asking at once get eight distinct ids"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex -- `reserve_locked/4` passed `allocate` the rows of other branches only
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/id_reservation_test.exs:114 -- "a lane asking twice in a row gets two ids"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex -- `standing/3` kept a row younger than a day instead of a row whose branch exists
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/id_reservation_test.exs:123 -- "a reservation ends with its branch, and its id goes to the next lane"
- [x] 1.2 Update `IdNext`'s moduledoc, which says nothing is reserved, and name the reservation file in `docs/agents/gates.md` beside the `ids` check. Verify `mix docs.rules` passes.
  {no-behavior: documentation}

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate reserve-requirement-ids-for-each-lane --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
