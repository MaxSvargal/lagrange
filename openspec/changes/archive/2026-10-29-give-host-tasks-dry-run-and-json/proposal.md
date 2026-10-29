## Why

The nine `lagrange_host` tasks (`converge`, `deploy`, `graders`, `logs`,
`pg_upgrade`, `probe`, `rehearse`, `rollback`, `status`) take no
`--dry-run` and no `--json`. An agent reads their prose output to decide
the next step, and a failure says what broke but not what to run:
`host.deploy` raises "deployed, but an item needs attention" and stops.
An operator cannot see what a deploy or rollback would do before it does it.

Depends on: `split-host-roles-by-extension` (it edits the same tasks and
scripts).

## What Changes

- `--dry-run` on every task that changes a host (`converge`, `deploy`,
  `pg_upgrade`, `rollback`): it prints the commands and the target host and
  runs nothing. `converge --dry-run` is Ansible's `--check --diff`.
- `--json` on every task: one object per item with `status`, `item`,
  `detail` and `next`, the same items the text lines show.
- Every failing item carries `next`, the command that moves it forward, and
  the text output ends with it.

## Non-Goals

- New runbooks. `host-several-products-on-one-host` adds products to a
  host; secrets rotation has no store to rotate from yet.
- Changing what the tasks do.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-096`, host tasks preview and report as
  data.

## Impact

`packages/lagrange_host/lib/mix/tasks/host.*.ex`, `LagrangeHost.Remote`,
and the status script's output.

## Consumers

- axonn: deploys and checks its host with these tasks.
- Reelsberry: its first deploy (`deploy-to-a-host`).

Cost: two flags per task over one result shape. Escape hatch: the text
output is unchanged without the flags.
