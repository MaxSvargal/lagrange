## Why

Two faults on the check host 178 on 2026-12-10 (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve.service.j2`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/fleet.yml`):

- `lagrange-console-serve.service` restarted every 5 seconds with
  `status=203/EXEC`: its `ExecStart` binary,
  `SERVE_ROOT/current/bin/RELEASE`, did not exist. `lagrange-serve` removes
  `current` when a first release never answers its probe (no previous one to
  go back to), and the unit, enabled by the converge, has `Restart=on-failure`
  with no start limit, so it fails forever, at boot too.
  `deployment/FR-345` describes the unit and says nothing of a host with no
  release.
- `/etc/lagrange/fleet.key` was `0640`, owned by the mirror owner, with the
  loop group (`deployment/FR-480`, change describe-the-host-fleet-in-one-file).
  ssh refuses a private key whose owner is the calling user when its group or
  others can read it ("UNPROTECTED PRIVATE KEY FILE"), so the owner itself,
  root on 178, which the health collector runs ssh as, could not use the key.
  The check-host key and an installed forward key had the same shape.

Evidence (at 467565d783):

- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve.service.j2:17` restarts on failure every 5 s with no start limit or condition.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve:98` removes `current` when a first release never answers.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/fleet.yml:19` installs the fleet key `0640` owned by the mirror owner.

## What Changes

- The serve unit starts only when its release binary is executable
  (`ConditionFileIsExecutable`), so with no release it stays inactive instead
  of failing; and a start limit (5 starts in 600 s) puts a release that keeps
  crashing into the failed state, which the health pass already reports.
  `lagrange-serve` clears that state before each restart it makes, so a new
  release starts its count afresh (`deployment/FR-2626`).
- The client keys the loop group shares are owned by a system account that
  runs nothing (`lagrange-keys`, `nologin`, no home) and stay `0640` with the
  loop group; the mirror owner, which owned them, joins the loop group to read
  them (`deployment/FR-2627`).

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `loop-host`: two ADDED requirements (`deployment/FR-2626`,
  `deployment/FR-2627`). `deployment/FR-480` in its approved change still
  names the mirror owner as the key's owner; `deployment/FR-2627` narrows
  that once both are archived.

## Impact

Apps: lagrange_host.

- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve.service.j2`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`,
  `tasks/group.yml`, `tasks/fleet.yml`, `tasks/check_hosts.yml`,
  `tasks/mirrors.yml`, and the local-play tests that set the owner variables.
