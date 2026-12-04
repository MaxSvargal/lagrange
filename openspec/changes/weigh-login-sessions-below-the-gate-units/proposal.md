## Why

The loop host 217 runs its gates, heavy runs and loop units in the owner's user manager (`user@1000.service`:
`lagrange-runs.slice`, `heavy.slice` at `CPUWeight=1000`
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/heavy.slice.j2:6`), `prepush.slice`). Everything a person starts from a login shell runs outside it,
in `user-<uid>.slice/session-*.scope`: an agent session in a person's account, a draft script, a test run started by
hand. systemd gives each of those slices the same CPU weight as the owner's manager and no quota, so one person's
ad-hoc work takes as many cores as all the gates together, and the load-average admission of `lagrange-lane-gate`
then refuses the gates themselves with `the host is busy`.

The owner asked on 2026-12-03 (translated): "This must be controlled and prevented at the system level. Agents may run
tests in their tasks; that must not put a heavy load on the host." and then "Apply the recommendations and make sure
everything is properly tested and really works."

## Evidence

- MEASURED 2026-12-03 on 217 (16 vCPU), by the orchestrator, read only: one-minute load 48, `/proc/pressure/cpu`
  `some avg60` 68 to 80, 37% of the CPU idle while lane-gate claims were refused as busy. The heaviest consumers were
  draft scripts in `user-1002.slice` session scopes (about 4 cores and more), the Axonn sandbox account (about 2.7
  cores) and ad-hoc sessions in `user-1000.slice` session scopes; none ran through a loop or a gate.
- MEASURED 2026-12-03 after a runtime hotfix (`systemctl set-property --runtime`: `user-1002.slice` and
  `user-1003.slice` CPUWeight 25, CPUQuota 400%, MemoryHigh 25%; `user@1000.service` CPUWeight 1000): one-minute load
  22, the `cpu.pressure` of `user@1000.service` about 4. The hotfix is lost on reboot and on a new person account.

## What Changes

- **`deployment/FR-1941`: login sessions weigh less than the gate units.** The `loop_host` role writes a drop-in for
  each login account's user slice other than the owner's (uid 1000 to 59999 in the passwd file) that gives its
  sessions a low CPU weight, a CPU quota and a memory ceiling, and a drop-in for the owner's user manager that gives
  the gate units a high CPU weight. System accounts, such as the sandbox account, keep systemd's defaults (SCR-001). The owner's own login sessions keep the default weight,
  below the user manager's.

## Non-Goals

- Admission by pressure: `admit-a-gate-run-by-cpu-pressure-and-free-memory`.
- Moving person work into the loops: that is a rule for operators and orchestrators, written into the products'
  operations docs.
- The Axonn sandbox account, a system account whose units its own role caps.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1941`.

## Metric

- `cpu.pressure` `some avg60` of the owner's `user@<uid>.service` on 217 while person sessions run: under 10 (4 after
  the hotfix).
- Lane-gate claims refused as busy while 25% or more of the CPU is idle: none in a week.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml`, `defaults/main.yml`, two templates.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
