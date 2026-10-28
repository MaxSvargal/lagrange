## Why

A product learns that its configuration is wrong when the release boots on
the host, or later, at the first mail or charge. `check-the-product-at-boot`
moves that failure to boot, and `add-the-extension-contract` adds each
extension's `boot_checks/0`. Both still need a running release. An agent
or operator changing config, adding an extension or preparing a host has
no command that answers "will this boot" before the deploy.

Depends on: `check-the-product-at-boot`, `add-the-extension-contract`.

## What Changes

- `mix lagrange.doctor` runs the same boot-check list the release runs,
  without starting the supervision tree, and prints one
  `ok|warn|fail CHECK DETAIL` line each, the format `mix host.status` uses.
- Each failing line ends with the command or key that fixes it.
- `--json` prints the results as a list of objects. The exit status is
  non-zero when any check fails.
- `--env prod` loads `config/runtime.exs` with the env file a host would
  use, so missing production keys show before a deploy.
- `mix host.deploy` runs the doctor against the release's env before it
  switches slots.

## Non-Goals

- Checks that need the host, such as disk or units. `mix host.status`
  owns those.
- A second check list. The doctor runs the boot checks and nothing else.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-073`, the boot checks run on demand.

## Impact

`lagrange.doctor` in the kernel package (`lagrange_platform` until `split-the-platform-package`), the boot
check runner from `check-the-product-at-boot`, and `host.deploy`.

## Consumers

- axonn: runs it in `mix host.deploy` and in its dev setup.
- Reelsberry: runs it before its first deploy (`deploy-to-a-host`).

Cost: one task over an existing list. Escape hatch: `--skip CHECK` names a
check to leave out, printed in the output.
