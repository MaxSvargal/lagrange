## Decisions

The reader is a kernel tool that an extension turns on by naming its units, the `roles.exs` `vars` pattern of `deployment/FR-098`. `lagrange_host` names no gateway, and a product without hosting installs a reader with nothing to count.

`mix host.probe` reads the reader's `ok|warn|fail ITEM DETAIL` lines through `LagrangeHost.Report.parse/2`, the parser `mix host.status` already uses. A reader that exits non-zero with no line, as a host not yet converged does, warns rather than fails.

The alert check runs as an unprivileged user under `NoNewPrivileges`, and `/proc/<pid>/fd` of another user's process needs root. The watch unit runs the reader first with `ExecStartPre=-+`, as the ping drop-in runs its `ExecStopPost=+`. It writes `descriptors.json` into the alert state directory, mode 0644, and the check reads a record no older than 180 seconds. A failed record does not fail the check or its `host-minute` ping.

The alert follows the filesystem rows. `descriptor_level/1` picks warning at 50% and critical at 80%, the probe's threshold, and the row holds two checks before it fires.

Enforcement: `test/descriptors_test.exs` in `lagrange_host` runs the reader over a fake `/proc` and `systemctl`, `mix host.probe` over a stub runner, and the alert's Python tests. `host_playbook_test.exs` in `lagrange_hosting` checks the variable follows the extension.

## Reuse record

- `LagrangeHost.Report.parse/2`, made public, from `mix host.status`.
- `lagrange-status`'s templated default, `os.environ.get(..., "{{ ... }}")`, for the unit list.
- `product-sandbox-launch`'s split between a privileged writer and an unprivileged reader of its record.
- `product-alert`'s `Alerter.observe/7` and the filesystem rows' hold and escalation.
- The alerting role's unit loop, which installs the changed watch unit with no new task.

## Alternatives

- Giving the alert user `CAP_SYS_PTRACE` lets it read the platform's memory. Rejected.
- A separate root timer adds two units and a timer for what one `ExecStartPre=+` line does.
- A hosting-owned script with a probe drop-in directory adds a registry the platform does not have.
