## 1. Format an edited file

- [ ] 1.1 Write `verification/FR-1161/S1` to `S5` first in `packages/gatehouse_openspec/test/claude_plugin_format_on_edit_test.exs`, red while the script is absent. Then add `priv/claude_plugin/scripts/format-on-edit.sh` by design D1 and D2 and its entry in `priv/claude_plugin/hooks/hooks.json`. Oracle: an Elixir file under a gated root is passed to `mix format` from that root with the stamp's deps path; any other file is not; the script exits 0 even when `mix format` fails.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
