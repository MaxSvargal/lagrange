## 1. Cancel a running run

- [x] 1.1 Write `testing/FR-1324/S1` to `S5` first in `packages/gatehouse/test/gatehouse/heavy_cancel_test.exs`; red while `cancel/2` refuses a running run. Then record `command_pid` on admission, stop the tree and finish the ticket by designs D1 to D4, and let `mix gatehouse.heavy cancel` reach it. Verify the file's tests and `heavy_queue_test.exs`, `heavy_wait_test.exs` unedited. Fault-injection plan: signal only the command pid, not its descendants; S1 finds the grandchild alive. Oracle: the 45-minute hold of 2026-11-17, which ended only when the BEAM was killed by pid.
  - Fault-injection: signalled only the command pid, not its descendants (`stop_tree` started from `[root]`).
  - Caught-by: `heavy_cancel_test.exs` testing/FR-1324/S1 (grandchild alive) and S5.

## 2. Supersede by key

- [x] 2.1 Write `testing/FR-1325/S1` to `S5` first in `packages/gatehouse/test/gatehouse/heavy_supersede_test.exs`; red while `enqueue/2` supersedes only queued ancestors. Then add `supersede: true` and `--supersede` by designs D5 and D6. Verify the file's tests and `heavy_order_test.exs` unedited. Fault-injection plan: match on the command's first word only; S3 ends a `mix test.lanes` run. Oracle: S3's second run still running.
  - Fault-injection: matched on the command's first word only (`hd(ticket["command"]) == hd(command)`).
  - Caught-by: `heavy_supersede_test.exs` testing/FR-1325/S3 (the other command's run was cancelled).

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate cancel-a-running-heavy-run-and-supersede-by-key --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
