## 1. One prover per base commit

- [x] 1.1 Write `coding-loop/FR-260/S1`, `S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/base_proof_test.exs`, red on the branch point. Then add `TurnSlots.take_one/1` and `held?/1` (design D1), `HostProfile.proofs_dir/1`, `Lagrange.Loop.BaseProof` with the hold and the red file (D3), pass `proofs:` from `Runner` and have `Preflight.red_base/2` prove through it and append the pass to the checkout's ledger (D2). Verify S1, S3, S4 and `preflight_test.exs` unedited. Oracle: a preflight that runs the gate without taking the hold calls the finish gate in S1; a stale check that trusts any existing file never calls it in S3.
  - Verify: `mix test test/lagrange/loop/base_proof_test.exs test/lagrange/loop/preflight_test.exs` in lagrange_loop, green.
  - Fault-injection: `take_one/1` without the stale check and `held?/1` trusting any file.
  - Caught-by: coding-loop/FR-260/S3 (times out waiting for the dead hold); S1 was red before `BaseProof`.
- [x] 1.2 Write `coding-loop/FR-260/S6` in `packages/lagrange_host/test/loop_host_green_proving_test.exs` and `S2` in `base_proof_test.exs`. Then have `lagrange-green` write and remove `lagrange-green-proving` (D4) and `BaseProof` read it through the base remote's mirror. Verify S2, S6 and the other `loop_host_green_*` tests unedited. Oracle: a record removed before `update-ref` lets S2's waiter see neither green nor marker and prove itself; a record never removed fails S6's check after the verdict.
  - Verify: `mix test` of `loop_host_green_proving_test.exs`, `loop_host_green_since_test.exs`, `loop_host_green_proof_test.exs` and `loop_host_green_retry_test.exs` in lagrange_host (16 passed), and `base_proof_test.exs` in lagrange_loop, green.
  - Fault-injection: `lagrange-green` without the line writing `lagrange-green-proving`; `BaseProof.once/3` skipping its green-proof clause.
  - Caught-by: coding-loop/FR-260/S6 (both tests fail); coding-loop/FR-260/S2 (both tests fail).
- [x] 1.3 Write `coding-loop/FR-261/S1` first in `packages/lagrange_loop/test/lagrange/loop/green_start_test.exs`. Then add `Git.start_point/3` and have `Runner.run/3` cut the branches from it and run the preflight on it, keeping `base` for the rest (D6). Give `coding-loop/FR-239/S3` in `preflight_test.exs` the commit of `main` as its base, since a base of main now starts from green there. Verify S1 and `preflight_test.exs`. Oracle: a start point that ignores the change's files starts the edited change from green in S1; one that maps every base to green skips the gate given a commit.
  - Verify: `mix test test/lagrange/loop/green_start_test.exs test/lagrange/loop/preflight_test.exs test/lagrange/loop/base_proof_test.exs` in lagrange_loop, green; S1 was red before `start_point`.
  - Fault-injection: `start_point/3` without the change check; `start_point/3` mapping every base to green.
  - Caught-by: coding-loop/FR-261/S1 ("a change edited on main after green keeps main"; "a base given as a commit keeps it and proves it").

## 2. The watch

- [x] 2.1 Write `coding-loop/FR-260/S5` in `packages/lagrange_loop/test/lagrange/loop/watch_base_proof_test.exs`. Then have `Watch.tick/2` read the prover (D5) and `decide/2` hold ready changes while one exists. Verify S5 and `watch_test.exs` unedited. Oracle: a `decide/2` without the hold clause starts the change in S5.
  - Verify: `mix test test/lagrange/loop/watch_base_proof_test.exs test/lagrange/loop/watch_test.exs test/lagrange/loop/claims_test.exs test/host_parity_test.exs` in lagrange_loop, green; S5 was red before the hold.
  - Fault-injection: the `decide/2` hold clause never matching.
  - Caught-by: coding-loop/FR-260/S5.

## 3. Review fixes

- [x] 3.1 Add the bare-branch case of `coding-loop/FR-260/S2` to `base_proof_test.exs` (a waiter with base `main`). Then have `BaseProof.mirror/2` resolve a bare branch through `branch.<branch>.remote`, else `origin` (D4). Verify S2. Oracle: a mirror lookup that needs `remote/branch` finds no green record for base `main`, and the waiter proves itself.
  - Verify: `mix test test/lagrange/loop/base_proof_test.exs` in lagrange_loop, green (8 passed).
  - Fault-injection: the bare-branch fallback naming a remote that does not exist.
  - Caught-by: coding-loop/FR-260/S2 ("a bare branch base finds the green proof through origin").
- [x] 3.2 Write `coding-loop/FR-261/S2` in `green_start_test.exs`. Then have `Runner` keep the start point in `st.brings` and `bring_base` and its conflict path bring it instead of the base; a resumed loop computes it with `Git.start_point/3` (D6). Verify S2, S1 and `base_merge_test.exs` unedited. Oracle: a `bring_base` on `st.base` merges main before the coder's turn.
  - Verify: `mix test test/lagrange/loop/green_start_test.exs test/lagrange/loop/base_merge_test.exs` in lagrange_loop, green.
  - Fault-injection: `bring_base` bringing `st.base` again.
  - Caught-by: coding-loop/FR-261/S2 (both tests fail).
- [x] 3.3 Write `coding-loop/FR-260/S7` in `watch_base_proof_test.exs`. Then have `Watch.tick/2` pass `:unproven` (start commit of each approved change nobody proves) and `decide/2` start one line per such commit per tick, the rest waiting without a seat (D5). Give `coding-loop/FR-016/S5` in `locks_test.exs` and `coding-loop/FR-018/S1` in `plan_approval_test.exs` a proven base (`origin/green` at main), since both start several lines from one commit. Verify S7, S5, those two and `watch_test.exs` unedited. Oracle: a `decide/2` without the per-commit limit starts both lines in S7.
  - Verify: `mix test test/lagrange/loop/watch_base_proof_test.exs test/lagrange/loop/watch_test.exs test/lagrange/loop/claims_test.exs test/lagrange/loop/locks_test.exs test/lagrange/loop/plan_approval_test.exs` in lagrange_loop, green, and the whole lagrange_loop suite.
  - Fault-injection: `one_prover/3` returning its lines unchanged.
  - Caught-by: coding-loop/FR-260/S7 ("one line per unproven start commit starts in a tick").

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate share-one-base-proof-per-commit --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
