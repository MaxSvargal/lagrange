## Why

The gate already generates the starter product into `tmp/starter` with
`lagrange_platform.install` and checks that it compiles with warnings as
errors, passes its tests and names no internal module (`Ops.Starter`,
`platform/FR-065`). It registers no extension, never boots as a release
and never meets a playbook. So the installer, the boot check, the
extension contract and the playbook generation are each tested alone, and
their seams are tested only by axonn and Reelsberry at a pin bump.

A committed `examples/` product would drift from the installer. The
generated starter cannot.

Depends on: `install-extensions-with-igniter`, `diagnose-a-product`,
`split-host-roles-by-extension`.

## What Changes

- After generating the starter, the step installs one extension (storage)
  with its installer, runs `mix lagrange.doctor`, builds the release,
  boots it and runs the `summarize` pipeline once against the model-access
  fake.
- The starter keeps its host data: `ops/host.exs`, a placeholder inventory,
  the Ansible pin and collections.
- It writes the playbook with `mix lagrange.host.playbook` and
  syntax-checks it with `mix host.converge --dry-run -- --syntax-check`.
- The starter README links this step as the worked example.

## Non-Goals

- A committed example tree.
- A molecule converge on every gate run. The rehearsal checks the
  playbook's syntax and roles; molecule stays in the host lane.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-076`, the starter installs, boots, runs and
  syntax-checks its host playbook in the gate.

## Impact

`ops/lib/starter.ex` and its gate step.

## Consumers

- axonn and Reelsberry: every seam they rely on at a pin bump is tested
  together before the pin moves.
- New products: the starter is the reference.

Cost: one longer gate step. Escape hatch: the step runs in prepush only
when the diff touches a package it covers.
