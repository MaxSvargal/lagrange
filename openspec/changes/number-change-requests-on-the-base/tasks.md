## 1. Allocate an SCR number

- [ ] 1.1 Write `verification/FR-1391/S1` to `S3` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_scr_new_test.exs` over a bare remote and two worktrees of one clone in a temp dir, with two concurrent tasks for S1; S1 is red on the base, which has no task. Then add `Gatehouse.OpenSpec.ScrNumber` over `IdReservations.reserve/3` and `IdClaims`, and `mix gatehouse.openspec.scr_new`. Oracle: an allocator that reads the base alone gives both worktrees of S1 the number 016. {tokens: 60000}
  Verify: `cd packages/gatehouse_openspec && mix test test/mix/tasks/gatehouse_openspec_scr_new_test.exs test/gatehouse/open_spec/id_reservation_test.exs` green.
- [ ] 1.2 After 1.1, name `scr_new` in the template `packages/gatehouse_openspec/priv/openspec/templates/scr.md`, the schema's SCR instruction and the runner's SCR prompt in `packages/lagrange_loop`, with a prompt test asserting the command is named. Verify: `cd packages/lagrange_loop && mix test test/role_prompt_test.exs` green. {tokens: 15000} {no-behavior: instruction text; graded by the prompt test} {tier: standard}

## 2. Check and repair

- [ ] 2.1 Write `verification/FR-1392/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/scr_numbers_test.exs` over change trees in a temp dir; S1 is red on the base, which passes. Then add the `scr numbers` step to `openspec.check`. Oracle: a step that compares whole file names passes `016-a.md` and `016-b.md` of S1. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/scr_numbers_test.exs test/gatehouse/open_spec/checks_test.exs` green.
- [ ] 2.2 After 1.1 and 2.1, write `verification/FR-1393/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/land_scr_renumber_test.exs` over a base and a branch built with git in a temp dir and landed through `Lagrange.Loop.Land`; S1 is red on the base, which moves no SCR. Then move undecided colliding SCRs in `Gatehouse.OpenSpec.Renumber` and run it from `Lagrange.Loop.Land` before the merge, committing the moves on the branch. Oracle: a renumber that moves the file but rewrites no citation leaves `SCR 016` in the tasks of S1. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/mix/tasks/gatehouse_openspec_renumber_test.exs` green, and `cd packages/lagrange_loop && mix test test/lagrange/loop/land_scr_renumber_test.exs test/lagrange/loop/land_queue_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate number-change-requests-on-the-base --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
