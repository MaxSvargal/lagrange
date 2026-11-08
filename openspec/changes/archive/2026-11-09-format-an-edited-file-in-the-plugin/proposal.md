## Why

The global `elixir` Claude plugin formatted a file after each edit, and ran `mix precommit` before each commit, which duplicated our own gate. With that plugin off for this project, edits are no longer formatted until `mix fix` or the precommit run, so the format diff lands late and noisy.

## What Changes

- The plugin's `PostToolUse` hook for `Edit|Write|MultiEdit` also runs `format-on-edit.sh`, which runs `mix format` on an edited `.ex`, `.exs`, `.heex` or `.leex` file under a directory holding `.gatehouse.exs` (`verification/FR-1161`).
- The script exits 0 always; a format failure goes to stderr and never blocks the edit.

## Non-Goals

- Compiling or testing: `scoped-tests.sh` and the gates do that.
- Formatting files outside a gated checkout.

## Impact

- `packages/gatehouse_openspec`: `priv/claude_plugin/scripts/format-on-edit.sh`, `priv/claude_plugin/hooks/hooks.json`, `test/claude_plugin_format_on_edit_test.exs`.
- Capability: `verification`.

## Consumers

- Every session with the plugin: an edit leaves the file formatted.
  Cost: one `mix format` run per Elixir edit.
  Escape hatch: none needed; a failure never blocks.
