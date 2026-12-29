## 1. The signal rule (`testing/FR-1634`)

- [x] 1.1 Write `testing/FR-1634/S1` and `S2` first in `ops/test/gates/group_kill_test.exs`: the new refused and passing examples, red on the base where `String.trim(` and an `env` lead are not read; the tree scans are then red naming `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`, `packages/lagrange_host/test/loop_host_lane_gate_heavy_stop_test.exs` and the two `env kill` lines of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. Then extend the Elixir pattern and the shell lead, prove the stray sweep's target positive, parse the two tests' pid files into an integer above 1, and the pid file of `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex` likewise. Fault-injection plan: drop `String.trim\(` from the pattern (caught by S1's first two cases); drop the `env` lead (caught by S1's `env kill` line and by the tree scan on the stray sweep); refuse `-0` as well (caught by S2's `-0` case). {tokens: 30000} {tier: standard}
  Verify: `cd ops && mix test test/gates/group_kill_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the stray sweep signals its pid without testing it is above 0
  Caught-by: ops/test/gates/group_kill_test.exs -- "no script, playbook or template signals a target that can be empty or negative"

## 2. The shield (`deployment/FR-1690`, `testing/FR-1635`)

- [ ] 2.1 Write `deployment/FR-1690/S1` and `S2` first in `packages/lagrange_host/test/loop_host_kill_shield_test.exs`, red on the base where no shield exists and the entry starts `LANE_GATE_AS` directly. Then add `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-killshield`, the shield in front of the run unit's command in `lagrange-lane-gate`, and its install task in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml`. Fault-injection plan: compare the pid's high word instead of the low one (caught by S1, kill(-1, 0) then passes); return ALLOW for the x86_64 call (caught by S1); start the command unshielded when the check passes (caught by S2's first log); keep the shield after a failed check (caught by S2's second log). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_kill_shield_test.exs` green (run on 178).
- [ ] 2.2 Write `testing/FR-1635/S1` first in `packages/gatehouse/test/gatehouse/heavy_guard_shield_test.exs`, red on the base where the guarded command's kill(-1, 0) succeeds. Then install the filter in the guard's child in `packages/gatehouse/priv/heavy_guard.pl`. Fault-injection plan: skip the filter (caught by S1); compare the pid with 0 instead of -1 (caught by S1, kill(-1, 0) then passes). {tokens: 20000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_guard_shield_test.exs test/gatehouse/heavy_signal_test.exs` green (run on 178).

## 3. The alert (`deployment/FR-1691`, `deployment/FR-1692`)

- [x] 3.1 Write `deployment/FR-1691/S1` and `deployment/FR-1692/S2` first in `packages/lagrange_host/test/loop_host_kill_shield_test.exs` and `deployment/FR-1692/S1` in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`, red on the base where `killed` is not a verb, the collector writes no `killed-host.txt` and the pass knows no `killall:178`. Then add the `killed` verb to `lagrange-lane-gate`, `killed()` to `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`, and the finding with its limit `killall_units: 10` to `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex` and `health_pass.ex`. Fault-injection plan: count exit-137 lines too (caught by FR-1691/S1, the count becomes 4); count a burst of exactly 10 (caught by FR-1692/S1's second pass); ask every repository (caught by FR-1692/S2's single ask); keep the file when the host is down (caught by FR-1692/S2). {tokens: 35000} {tier: standard}
  Verify: the two test files green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- a second with exactly the limit of killed units counts as a burst
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs -- "deployment/FR-1692 a burst of SIGKILL on the check host over 10 units ended by SIGKILL in one second is killall:178, 10 or fewer is none"

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate refuse-a-kill-of-every-process-to-a-check-run --strict`, and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
