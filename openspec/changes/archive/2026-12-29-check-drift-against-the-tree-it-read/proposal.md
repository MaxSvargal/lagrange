## Why

The drift check runs the deployed build tree's playbook, so after a deploy that moves the Lagrange pin, the summary on disk still describes the previous tree until the daily timer runs. On staging on 2026-11-09 `mix host.deploy` exited 3 after a good cutover because `lagrange-status` read a summary with five findings checked against the old tree, which the new tree fixed. The summary does not say which tree it checked, so neither the status nor a person can tell a stale finding from a real one.

## What Changes

- **The summary names its tree.** `product-drift-summarize` writes the tree's commit and the Lagrange ref in its `mix.lock` into the summary.
- **The status tells a stale summary from drift.** When the build tree's commit is not the one the summary checked, `lagrange-status` reports `warn drift checked <old>, tree at <new>; a check is pending` instead of failing on the findings.
- **A tree change starts the check.** A `<product>-drift.path` unit starts the drift service when the build tree's `.git/HEAD` changes, so a deploy is followed by a check of the tree it deployed, with no sudo rule added.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: the drift summary names the tree it checked; a summary of an older tree is pending, not failed; a tree change starts a check.

## Impact

- `lagrange_host`: `roles/drift/files/product-drift-summarize`, `roles/drift/templates` (one `.path` unit), `roles/drift/tasks/units.yml`, `roles/platform/files/lagrange-status`; their tests.
- `lagrange_observability`'s `HostDrift` reads the summary's counts and is unaffected by the added keys.

## Non-Goals

- Running the check synchronously inside `mix host.deploy`, which needs a sudo grant (the owner's call).

## Consumers

- Axonn and Reelsberry staging deploys stop exiting 3 on a summary of the previous tree.
