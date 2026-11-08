## Context

`scoped-tests.sh` finds the nearest `.gatehouse.exs` root and reads the deps and build paths from the checkout's `_build/gatehouse_prepared` stamp (`verification/FR-1051`).

## Decisions

### D1. A separate script beside scoped-tests

`format-on-edit.sh` is its own `PostToolUse` entry, so a format failure cannot change the test hook's exit code. It takes the root and the stamp paths as `scoped-tests.sh` does, falling back to the root's `deps/` when no deps path is set.

### D2. Never blocks

Only the extension and the root decide whether it runs. It runs `mix format <file>` from the root and exits 0; a failure prints its output to stderr.

## Enforcement

- `verification/FR-1161/S1` to `S5`: `packages/gatehouse_openspec/test/claude_plugin_format_on_edit_test.exs`, a `mix` stub on `PATH`.
