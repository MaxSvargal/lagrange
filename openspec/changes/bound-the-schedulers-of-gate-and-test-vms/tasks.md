## 1. Gate runner

- [x] 1.1 Run `packages/lagrange_engine` and `packages/lagrange_kernel` suites with `ERL_AFLAGS="+S 2:2 +sbwt none +sbwtdcpu none +sbwtdio none"` under `mix gatehouse.flake --repeat 5` on the loop host and record each as `MEASURED` in the design. Verify every run passes or each failure has a named cause. {no-behavior: a measurement; the logic is graded by 1.2 to 1.4}
  Verify: `ERL_AFLAGS="+S 2:2 +sbwt none +sbwtdcpu none +sbwtdio none" mix gatehouse.flake packages/lagrange_kernel/test --repeat 5` and the same for `packages/lagrange_engine/test`: 5 of 5 runs passed each; the recorded `MEASURED` rows are in design.md (run on a 14-core macOS machine, not the loop host).
- [x] 1.2 Write `testing/FR-1284/S1` first in `packages/gatehouse/test/gatehouse/budget_schedulers_test.exs`, red while `child_env/2` adds no `+S`. Then add `Gatehouse.Budget.vm_flags/1` and the share by design D1 and D2. Verify S1 and `testing/FR-908/S1`. Fault-injection plan: drop the floor of two; S1's first case reads `+S 0:0`. Oracle: a share that ignores units passes the second case and fails the third.
  Verify: `mix gatehouse.flake packages/gatehouse/test/gatehouse/budget_schedulers_test.exs` (S1 red on the base, green after) and `packages/gatehouse/test/gatehouse/budget_env_test.exs` (`testing/FR-908/S1`, its calls pass `setting: :off` because the default share now adds `+S`), `budget_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget/schedulers.ex -- `@min` set to 0, so a 16-scheduler VM over 32 seats got `+S 0:0`
  Caught-by: packages/gatehouse/test/gatehouse/budget_schedulers_test.exs:19 -- "the share follows the seats and the units, two at least"
- [x] 1.3 Write `testing/FR-1284/S2` first in the same file, red while a second `child_env` call in one VM takes the runner's own `+S` for the operator's. Then add the start-time snapshot by design D3. Verify S2. Fault-injection plan: read `ERL_AFLAGS` from the live env on each call; the lane call keeps the gate's `+S` and a test of two calls in one VM fails. Oracle: a snapshot that drops an operator's `+S 6:6` fails S2.
  Verify: `mix gatehouse.flake packages/gatehouse/test/gatehouse/budget_schedulers_test.exs` (S2 cases).
  Fault-injection: packages/gatehouse/lib/gatehouse/budget/schedulers.ex -- `started/1` read the live `ERL_AFLAGS` on every call, so the second call kept the first call's `+S 14:14` where the lane's share was `+S 7:7`
  Caught-by: packages/gatehouse/test/gatehouse/budget_schedulers_test.exs:49 -- "a second export in one VM keeps the operator's value, not the first export's"
- [x] 1.4 Write `testing/FR-1284/S3` first in the same file, red while `vm_schedulers` is an unknown key. Then add the key and `GATEHOUSE_VM_SCHEDULERS` by design D4. Verify S3 and `Gatehouse.Config` tests. Fault-injection plan: let the env override only `:share`; the second case holds `+S`. Oracle: an off that also drops the busy-wait flags fails S3's first case.
  Verify: `mix gatehouse.flake packages/gatehouse/test/gatehouse/budget_schedulers_test.exs` (S3 cases) and `packages/gatehouse/test/gatehouse/config_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget/schedulers.ex -- `setting/2` ignored `GATEHOUSE_VM_SCHEDULERS`, so `off` in the env still gave `+S 5:5`
  Caught-by: packages/gatehouse/test/gatehouse/budget_schedulers_test.exs:83 -- "the setting and the env turn the bound off or pin it"

## 2. Loop

- [x] 2.1 Write `coding-loop/FR-419/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/vm_schedulers_test.exs` with a stand-in `mix` and agent CLI that print their env. Then pass `GATEHOUSE_SEATS` and `Gatehouse.Budget.vm_flags/1` from `Lagrange.Loop.Gate.check/4` (local, scoped and remote) and the agent CLI's turn env. Verify S1, S2 and `gate_check_test.exs`, `gate_remote_test.exs`. Fault-injection plan: set the env in `check/4`'s local branch only; the remote line in S1 lacks `ERL_AFLAGS`. Oracle: env set only for the gate fails S1's turn half.
  Verify: `mix gatehouse.flake packages/lagrange_loop/test/lagrange/loop/vm_schedulers_test.exs` (red on the base), `gate_check_test.exs`, `gate_remote_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `check/4` set the share env only when no `:host` was given, so the remote line lacked `GATEHOUSE_SEATS` and `ERL_AFLAGS`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/vm_schedulers_test.exs:92 -- "a gate check and a turn carry the share"
- [ ] 2.2 After the change lands on the loop host, read the VMs' flags, the run queue and `vmstat` context switches a second at a comparable load and record them as `MEASURED` in the design. Verify fewer switches a second than the 300k of 2026-11-14. {no-behavior: a measurement on the host} {tier: standard}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate bound-the-schedulers-of-gate-and-test-vms --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
