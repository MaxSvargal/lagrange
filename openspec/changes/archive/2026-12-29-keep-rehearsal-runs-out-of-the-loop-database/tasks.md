## 1. Sandbox and guard

- [x] 1.1 Write `coding-loop/FR-378/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/rehearsal_sandbox_test.exs` with the scripted coder and a fake CLI; S1 and S2 are red on the base, where the scratch loop's rows stay in the database, and S3 is red where no guard exists. Then add `Rehearsal.sandbox/1` (design D1), the marker, and the validation `Lagrange.Loop.Store.OutsideRehearsal` on the create actions of `Loop`, `TaskRun`, `Event` and `Item` (design D2). Verify S1 to S3 and the whole `lagrange_loop` suite. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- the scratch loop runs outside `sandbox/1`, with the guard off
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_sandbox_test.exs -- "a converged rehearsal leaves no row in the loop's database" (S1, with S2 and S3)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/store/outside_rehearsal.ex -- the guard alone is off (`if false and ...`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_sandbox_test.exs -- "a scratch repository's run is refused outside the sandbox and kept inside it" (S3)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- the sandbox is removed with the guard on
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_sandbox_test.exs -- "a converged rehearsal leaves no row in the loop's database" (S1 and S2: the guard refuses the scratch loop)

## 2. Cleanup

- [x] 2.1 Write `coding-loop/FR-379/S1` first in the same file, seeding rows with `Ash.Seed`; red on the base, where `gc` has no `--rehearsals`. Then add a primary `destroy` action to the four resources, `Rehearsal.leftovers/0` and `purge/0`, and `mix lagrange.loop gc --rehearsals [--dry-run]` (design D3). Verify S1. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex -- the `not File.exists?(row.repo_root)` filter is dropped from `leftovers/0`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearsal_sandbox_test.exs -- "gc --rehearsals removes the rows of gone scratch repositories only"

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-rehearsal-runs-out-of-the-loop-database --strict`. Verify each exits 0. {tokens: 15000} {no-behavior: gate runs; no logic}
  - Verified: `mix gatehouse.openspec.ids` and `openspec validate --strict` exited 0; `mix gatehouse.openspec.check` reports only the base finding `SpecRefs` at `openspec/specs/verification/spec.md:1038`; `mix precommit` as recorded in the lane hand-back.

## 4. Hosts

- [x] 4.1 After the deploy, run `mix lagrange.loop gc --rehearsals --dry-run`, then `mix lagrange.loop gc --rehearsals`, in the loop's checkout on each host account. Verify the dry run names 118 task runs on `dev1` and a second run prints "no rehearsal rows to remove". {person: person/001-remove-the-rehearsal-rows-on-each-host.md} {tokens: 5000} {no-behavior: a run on the host; the logic is graded by 2.1} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
