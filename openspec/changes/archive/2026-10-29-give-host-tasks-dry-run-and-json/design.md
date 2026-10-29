## Context

`host.status` prints `ok|warn|fail ITEM DETAIL` lines from the host's
status script, and `host.deploy` runs it after the deploy. The other tasks
print prose.

## Decisions

- **One result shape.** `%{status, item, detail, next}`, rendered as the
  existing line or as JSON. `mix lagrange.doctor` uses the same shape.
- **Dry run is the remote command list.** Each task already builds its
  remote argv before running it; the dry run prints that list.

## Reuse record

- The `host.status` line format, Ansible `--check --diff`,
  `LagrangeHost.Remote`.

## Enforcement

Tests keyed `deployment/FR-096/S1` to `S3` with the remote runner stubbed.

## Risks / Trade-offs

- **Ansible check mode skips `command` tasks.** Mitigation: the dry run
  says so in its output.
