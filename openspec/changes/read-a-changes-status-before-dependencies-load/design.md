## Context

`mix.exs` is evaluated before `deps.loadpaths`, so a product cannot call
`Gatehouse.OpenSpec.Metadata` there. RESHER reads `status:` with a regex in
`mix.exs` and guards it with a test. Every product with contract tests chosen
by status needs the same two pieces.

## Decisions

### D1. A `priv` file with no dependency

`priv/openspec/status.exs` defines one module with one public function. It
reads the file with `File.read/1` and takes the first `^status:` line,
quoted or not, with the regex RESHER proved
(`^status:[ \t]*["']?([\w-]+)`). The product requires it from
`deps/<dep>/packages/gatehouse_openspec/priv/openspec/status.exs` (git
dependency) or the path dependency's directory, after `File.exists?/1`, and
falls back to `"draft"` when the dependency is not fetched yet.

Rejected: a regex in each product's `mix.exs`. That is today's state, and
each product then needs its own agreement test.

### D2. Agreement is a check, not a test in each product

`Gatehouse.OpenSpec.EarlyStatusAgreement`, in the default check list, loads
the same file and compares it with the YAML parse for every open change. A
`.openspec.yaml` the regex misreads (a multi-line or anchored `status:`) is a
finding naming the change and both values.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex:14-22`:
  the parse needs `YamlElixir`.
- `ls packages/gatehouse_openspec/priv` (2026-11-23, origin/main
  `c75688f9c`): `claude_plugin`, `openspec`; no early reader.
- RESHER `resher@3affbe59:mix.exs:46-53` (`contract_test_paths/0`, open contract tests only
  when `implemented`) and `:58-65` (`change_status/1`, regex, default
  `"draft"`), and `resher@3affbe59:test/gates/change_metadata_test.exs:54-60` (the agreement
  test), all on RESHER origin/main `3affbe59`.
- RESHER archived change 192, design.md D6 item 3, and its inventory row
  `test/gates/change_metadata_test.exs ... MOVE 202:2.1`.
