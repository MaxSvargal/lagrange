## Context

The loop judges a gate by `Gate.parse/2`: step lines, then the gatehouse
summary line, then a compile failure, else `:harness`. A product's
`precommit` that runs on a check seat prints ExUnit's own lines, and the lane
gate prints its stop line last. Exit 124 is the lane gate's wall time
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:500`)
and nothing in the loop reads it.

## Evidence

All read on 2026-11-23 as dev2 on 130.17.17.61: `task_runs` and `events` of
`lagrange_loop_dev1` through a read-only transaction as dev1, and the gate
logs under `/home/dev1/loops/_loop/gates/`.

- Run e33e8502 (loop 6518486f, RESHER change 11, task 10.2), `gate_run`
  event 2026-11-23 07:11:51 UTC: exit 124, base 3affbe59, tree 5384a55d. Log
  `/home/dev1/loops/_loop/gates/6518486f-precommit-5384a55-3.log` (4918 lines):
  - line 1: `route mix precommit: local ... 219 s ... check-178 219 s +
    transport 2 s = 221 s (1 held, 0 queued, 3 heavy seats, 219 s median of 5
    history, load 3.1/48) -> check-178`
  - line 468: `Running ExUnit with seed: 865528, max_cases: 8`, 09:14:31
  - line 4850: `Finished in 3424.9 seconds (1291.8s async, 2133.1s sync)`
  - line 4852: `Result: 4688/4754 passed (8/8 doctests, 130/131 properties,
    4550/4615 tests), 375 excluded`, then `Failed: 1 property, 65 tests`
  - lines 4854 to 4917, 10:11:43: `ExUnit.Server` ETS errors from
    `ExUnit.OnExitHandler.register/1` in `run_setup_all/4`
  - line 4918: `lane-gate: seat 1 of resher ran over its wall time of 3600 s; stopped`
- The ask of e33e8502: "the gate failed and named no step, a harness fault
  (harness): its log ...-3.log, its last lines:" followed by the ETS lines
  only. The answer recorded at 2026-11-23 12:31:38 UTC: "retry unchanged: the
  gate died of harness faults (the ExUnit.Server ETS table vanished in
  setup_all, then the seat hit its 3600 s wall time)".
- The same loop's other two faults, for the record of why they are not in
  this change:
  - Run efdc677d (task 10.1), log `6518486f-precommit-5384a55-1.log`, gate
    2026-11-22 18:11:26 UTC exit 1: `Unchecked dependencies for environment
    test` for `/home/dev1/loops/_loop/slots/resher-95382337/6/deps/...` on
    check-178, then `route: check-178 refused the run (exit 1); running here`
    and the same list locally with `lock mismatch`. Slot 6 changed hands under
    the run: `slot_returned` events for loop 6518486f's parked run ce21354b
    at 09:56, 10:05, 12:21 and 15:29 UTC while its answers ran in slot 6 (the
    loop's outcome was `refused` since 09:47, so
    `packages/lagrange_loop/lib/lagrange/loop/gc.ex:375` `answering?/1` never
    counted it a holder), and loop da8e0e04 seeded slot 6
    (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:267` removes `deps/`).
    Covered by `coding-loop/FR-746` and `coding-loop/FR-796/S2`.
  - Run edcc6d7e (task 10.3): answers of loops 6518486f and da8e0e04 both
    restored into slot 6 (`worktree_restored` 2026-11-22 18:22:48 and
    18:23:06 UTC), then `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2992`
    returned slot 6 at the end of da8e0e04's turn (18:23:59) with no owner
    check, and da8e0e04's next answer switched it to
    `loop/193-translate-code-and-docs-to-english/da8e0e04` at 18:31:15 while
    edcc6d7e's turn ran. Its ask: "Slot 6 was switched to another loop's
    branch partway through this turn". Covered by `coding-loop/FR-746`
    ("gc and the slot's return SHALL leave such a slot held").
- `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:268`: `green = for
  %{"kind" => ^kind, "exit" => 0, ...}`, so the 3600 s stop is not a sample.

## Decisions

### D1. The stop line wins over every other reading

`parse/2` looks for the lane gate's stop line (`ran over its wall time of S
s; stopped`) or status 124 before it reads step lines. A stopped run's step
lines are partial, so they do not decide the verdict; `:wall_time` does. The
wall seconds come from the line, else from the check's recorded wall.

### D2. Findings from the last test result before the stop

The findings are one agent finding `tests` with the message of the last
`Failed: ...` line (or `N failures` line) printed before the stop, and the
tail is cut at that line, so shutdown noise never reaches an ask. With no
such line the finding is `no test result before the stop`.

### D3. No rerun unchanged

`:wall_time` is not `:seat_output`, so `coding-loop/FR-796`'s local rerun
does not apply, and the ask's kind is `wall_time`, which is not in the
`coding-loop/FR-793` retry kinds unless a policy names it. The ask names the
wall, the test time printed (`Finished in`), the route's prediction (line 1
of the log) and the failed count.

### D4. A stopped row is a sample at its wall

`duration/3` takes rows with exit 0, and rows with exit 124 at
`max(seconds, wall)`. A stop then raises the median the route reads; a
later green run lowers it again.

## Risks

- A product whose test output has no `Failed:` line gives D2's fallback
  finding; the stop is still named.
