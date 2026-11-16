## 1. Hold and digest by repository name

- [x] 1.1 Write `coding-loop/FR-516/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_pause_test.exs`: two fixture checkouts of one repository, a pause written from the first by the `pause --steward` command, a pass run from the second with an action queued; red on the base, where the pass acts. Then add one function that names the repository (design D1), the `repo` column on `Lagrange.Loop.Store.Hold` with its migration and backfill (D2), and key `Pause.pause/3`, `held/1` and `resume/2` by it. Verify S1, and the existing `steward_budget_test.exs` and `steward_shadow_test.exs`. Oracle: keying the name by `Path.basename(root)` of the checkout passes a plain clone and fails a lane worktree of the first checkout.
  Verify: S1, `steward_budget_test.exs` and `steward_shadow_test.exs` pass (18 tests).
  Fault-injection: naming the repository by `Path.basename(root)` of the checkout.
  Caught-by: `steward_pause_test.exs` "a pause typed in a lane worktree stops a pass run from the steward's checkout" and the name test.
- [x] 1.2 After 1.1, write `coding-loop/FR-516/S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_pause_test.exs`; red on the base, where the item sits under the second checkout's path. Then open and look up the digest item by name (design D3) and make `Inbox.items/1` list it beside the rows of `root`. Verify S2 and `steward_digest_test.exs`. Oracle: listing every open item of every path passes S2 and shows another repository's digest in the first checkout's inbox.
  Verify: S2 and `steward_digest_test.exs` pass.
  Fault-injection: `Inbox.items/1` listing every open steward item of every path.
  Caught-by: `steward_pause_test.exs` "a digest item written from the steward's checkout is listed from another checkout once" (control: another repository's digest stays out).

## 2. The unit's start condition

- [x] 2.1 After 1.1, write `coding-loop/FR-517/S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_pause_test.exs` over the check command's exit status and output, and `coding-loop/FR-517/S1` in `packages/lagrange_host/test/loop_host_steward_test.exs` over the rendered unit; both red on the base, where no check exists and the unit has no `ExecCondition`. Then add `mix lagrange.loop steward --check` (design D4) and the `ExecCondition` line in `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2`. Verify both. Oracle: a check that exits 1 on any error hides an unreachable database as a pause; S2 must also grade 255 for it.
  Verify: S2 (`steward_pause_test.exs`, 4 tests) and S1 (`loop_host_steward_test.exs --include local_play`, 9 tests) pass.
  Fault-injection: the check exiting 1 on any error, an unreachable database included.
  Caught-by: `steward_pause_test.exs` "the check exits 1 and names who paused while held, 0 once resumed, 255 when it cannot read".

## 3. The slot-node start wait

- [x] 3.1 The failure of `LagrangeHost.SlotRpcTest` "the cutover's health check answers beside a slot whose environment pins the node's port" (seed 658589, 2026-11-16) is a start wait of a fixed 30 s (`packages/lagrange_host/test/slot_rpc_test.exs:203`), and no open change owns it. Make `await_started/2` end on the node's readiness line or on the node's exit, whichever comes first, and drop the fixed 30 s (design D5). Verify: `cd packages/lagrange_host && mix test test/slot_rpc_test.exs`, then `mix gatehouse.flake packages/lagrange_host/test/slot_rpc_test.exs --repeat 20 --load 2` with 0 failures in 20, and record both in this line. {no-behavior: a test's wait, graded by the load harness}
  Verify: `mix test test/slot_rpc_test.exs` 3 passed. `mix gatehouse.flake packages/lagrange_host/test/slot_rpc_test.exs:65 --repeat 20 --load 2`: 20 runs, 0 failures (MEASURED 2026-11-16, 28 load processes). The whole-file run of 20 failed in 4 of its first 5 runs on a different test in the file, `rpc runs beside the slot node and skips the wait its peer costs the node` (`deployment/FR-086/S3`, the `asked < 1_500` bound at line 58, 3050 ms under load); that bound is a contract assertion, not this wait, and is handed back as an SCR.
  Fault-injection: a node that exits at boot (a bad `RELEASE_VM_ARGS` file) must fail the test within seconds with the node's output, not after 30 s.
  Caught-by: `slot_rpc_test.exs` "a slot node that exits at boot ends the wait at once with what it printed" (`+Zbogus` in `RELEASE_VM_ARGS`; 20 runs, 0 failures under load 2, MEASURED 2026-11-16).

## 4. Close

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hold-the-steward-by-repository-name --strict`. Verify each exits 0.
  Verify: `mix precommit` exit 0 (MEASURED 2026-11-16); `mix gatehouse.openspec.ids` 0 collisions; `mix gatehouse.openspec.check` exit 0 (spec-size findings are on the base); `openspec validate hold-the-steward-by-repository-name --strict` valid.
