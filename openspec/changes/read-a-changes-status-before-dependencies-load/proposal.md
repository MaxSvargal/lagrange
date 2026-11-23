## Why

A product's `mix.exs` decides which contract tests to compile from each
change's `status:`, and it does so before any dependency is loaded, so it
cannot call the platform's YAML reader:

- `Gatehouse.OpenSpec.Metadata.parse/1` reads `.openspec.yaml` with
  `YamlElixir` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex:14-22`),
  a dependency, and `text/2` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex:26`) needs the parsed map.
- `packages/gatehouse_openspec/priv/` ships only `claude_plugin` and
  `openspec`; nothing a `mix.exs` can `Code.require_file/1` before
  `deps.loadpaths`.

RESHER change `202-finish-retiring-gate-tests`, task 2.1, asks the
orchestrator for Lagrange drafts for the items of D6 of its archived change
192 (`192-retire-own-gate-tooling-tests`, design.md D6, item 3): the key
vocabulary of `.openspec.yaml` and reading the status before dependencies
load. RESHER does the read with its own regex in `mix.exs` (`change_status/1`,
`resher@3affbe59:mix.exs:58-65`), and a test (`resher@3affbe59:test/gates/change_metadata_test.exs:54-60`)
proves that regex agrees with the YAML parse. The key vocabulary half is
already approved Lagrange work (`hold-a-change-from-its-spec-file`,
`verification/FR-1271`); this change covers the status half.

## What Changes

- `priv/openspec/status.exs` in `gatehouse_openspec` (`verification/FR-1397`):
  a file with no dependency that defines `Gatehouse.OpenSpec.EarlyStatus.of/1`,
  the `status:` scalar of a change directory's `.openspec.yaml`, `"draft"`
  when the file or key is missing. A product's `mix.exs` requires it from the
  fetched dependency's path.
- `mix gatehouse.openspec.check` reports a finding for each open change whose
  `EarlyStatus.of/1` differs from `Metadata.text(parse(...), "status")`, so
  the early reader never drifts from the real one.

## Non-Goals

- The key list itself (`verification/FR-1271`, approved).
- Checking archived changes' keys. Archived metadata is frozen; RESHER's test
  can keep reading it until FR-1271 reaches the archive, if ever.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: adds `verification/FR-1397`, the early status reader and
  its agreement check.

## Impact

- New `packages/gatehouse_openspec/priv/openspec/status.exs`; one more check
  in the default list of `open_spec.ex`.
- RESHER can replace `change_status/1` and the agreement test with the
  platform file (202, task 2.2).
