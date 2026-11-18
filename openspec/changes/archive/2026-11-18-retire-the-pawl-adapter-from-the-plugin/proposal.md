## Why

`gatehouse_openspec` still ships a pawl adapter and tells products to
use it. `packages/gatehouse_openspec/usage-rules.md:6` says "Copy
`priv/claude_plugin/pawl/conf.sh` to `.loop/conf.sh` for pawl", and the
plugin's description in `.claude-plugin/plugin.json` and the root
`.claude-plugin/marketplace.json` ends "and a pawl loop template".
Lagrange no longer runs or edits pawl: the coding loop is `mix
lagrange.loop` in `lagrange_loop`, with lanes on `loop/CHANGE/lane-N`
branches. A product agent that reads the usage rules copies a shell
adapter for a loop the platform does not drive, and its gate list
(`pawl_gates`) drifts from `Ops.Gates` with no test.

MEASURED 2026-11-06 with `git grep -n pawl` outside archived changes:
nine lines in shipped or living text name pawl: the usage rule, the two
plugin descriptions, `conf.sh` itself (three lines), the 0.1.0
CHANGELOG entry, `docs/commit-conventions.md:110` ("`loop/` is created
by pawl") and `openspec/specs/deployment/spec.md:701` (the conformance
job's pinned kit).

## What Changes

- Delete `packages/gatehouse_openspec/priv/claude_plugin/pawl/`.
- `usage-rules.md` drops the copy instruction and names `mix
  lagrange.loop` as the loop a product runs.
- The plugin and marketplace descriptions drop "and a pawl loop
  template".
- `docs/commit-conventions.md` says `loop/` branches are created by
  `mix lagrange.loop` as `loop/<change-id>/lane-<n>`.
- The CHANGELOG's "Unreleased / Breaking" section records the removal
  and the migration: a product with `.loop/conf.sh` from the template
  deletes it and runs `mix lagrange.loop setup`.
- A test fails when any file the plugin ships names pawl.

## Non-Goals

- Changing pawl itself or any product's copy of `.loop/conf.sh`. The
  migration note tells products what to do; the removal does not touch
  their trees.
- `openspec/specs/deployment/spec.md:701`, the conformance job's pinned
  kit. It is a spec (read-only here) about CI, not the plugin, and
  retiring it is its own change.
- Renaming the `loop/` branch prefix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-220`.

## Impact

- `gatehouse_openspec`: `priv/claude_plugin/pawl/conf.sh` removed;
  `usage-rules.md`, `.claude-plugin/plugin.json`, `CHANGELOG.md`;
  `test/shipped_plugin_loop_test.exs` holds its scenarios.
- Root: `.claude-plugin/marketplace.json`, `docs/commit-conventions.md`.

## Consumers

- RESHER: replaces `scripts/pawl.sh` and its `pawl.conf.sh` with `mix
  lagrange.loop` under `review-and-land-a-finished-change`; after this
  change it also deletes any `.loop/conf.sh` copied from the template.
  Cost: one file removed.
- Axonn, Reelsberry: no copy of the template found in their gate
  configuration by this change; if one exists, the same one-file
  removal.
  Cost: none or one file.
  Escape hatch: a product that still runs pawl keeps its own copy of
  the template, which this change does not touch.
