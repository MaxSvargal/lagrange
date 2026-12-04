## Why

When a formatter plugin such as `Phoenix.LiveView.HTMLFormatter` is not
compiled, the `pre-commit` hook gatehouse ships collects the files
`mix format --no-compile` cannot format
(`packages/gatehouse/priv/githooks/pre-commit:65`,
`packages/gatehouse/priv/githooks/pre-commit:92`), prints a note, and
exits 0 (`packages/gatehouse/priv/githooks/pre-commit:113`). The files are
committed unformatted. In a product whose root `.formatter.exs` names the
plugin, that is every Elixir file of every commit in a worktree with no
dev build, and the first gate to say so is `mix precommit` or the push,
after the commit was made, and an exit 0 reads as a formatted commit. See
design, Evidence.

## What Changes

- **The hook refuses a file it cannot format.** When `mix format
  --no-compile` reports a formatter plugin that cannot be found, the hook
  refuses the commit, names each file and the plugin, stages nothing, and
  gives `mix compile` as the fix through its `fix:` line
  (`verification/FR-1101`, modified; the fix line is
  `pre_commit.formatter_unloaded`).
- **The hook still compiles nothing.** The refusal replaces the
  commit-as-is branch of `format-a-commit-without-compiling-the-dev-env`;
  the hook never starts a compile itself.

## Non-Goals

- Starting a compile in the hook (the archived change measured 91.7 s
  cold).
- Formatting without the plugin, which would write different text for
  the sigils the plugin owns.
- Changing which staged files are formatter inputs (`verification/FR-1290`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1101` (modified), a file the
  formatter cannot load its plugin for is refused.

## Metric

- Commits made by the hook with a file it could not format: every commit
  in a product worktree with no dev build today; target 0, falsified by a
  commit the hook accepted while its output held "cannot be found"
  (`verification/FR-1101/S4`).

## Impact

- gatehouse: `packages/gatehouse/priv/githooks/pre-commit` (a protected
  path: its edit waits for a person or the orchestrator),
  `packages/gatehouse/priv/refusal_fixes.tsv`, and the hook tests.
- Every product that installs the hooks: a commit in a worktree with no
  dev build now asks for `mix compile` first.
