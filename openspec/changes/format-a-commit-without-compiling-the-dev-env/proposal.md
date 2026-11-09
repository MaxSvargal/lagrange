## Why

The pre-commit hook (`packages/gatehouse/priv/githooks/pre-commit`,
`verification/FR-1101`) runs only `mix format` on the staged Elixir
files, yet on 2026-11-09 a person commit took 13 to 60 minutes. `mix
format` loads the project's `.formatter.exs` and its `import_deps`,
which starts a compile of the dev environment. In a fresh worktree
that is a cold full compile, and cloning `_build/dev` from a warm
worktree did not avoid it. A commit that waits an hour is a gate the
user pays for in time, and the format step buys nothing a cheaper
check does not.

## What Changes

- Find why `mix format` compiles in the hook: which `import_deps`
  entry, plugin or path dependency forces it, and why a cloned
  `_build/dev` does not satisfy it (stale mtimes, a different path,
  a lock stamp).
- Make the hook's format step compile nothing: format with a
  formatter configuration that needs no compiled dependency, or reuse
  the build the worktree already has. A file the hook cannot format
  without a compile is left as it is and named, never a reason to
  start one.
- Keep `verification/FR-1101` as it reads: staged files with no
  unstaged edits are formatted and staged again; partly staged files
  are refused with the commands that fix them.

## Non-Goals

- Dropping the format step or moving it to the push.
- Speeding up `mix compile` itself.
- Changing what `mix precommit` checks.

## Impact

- `packages/gatehouse/priv/githooks/pre-commit` and, if the cause is
  there, the formatter configuration the hook uses.
- The hook is a protected path: its edit waits for a person or the
  orchestrator under standing permission 3 (a patch that removes a
  false positive and loosens nothing).

## Related

`steady-the-commit-and-push-gates`, `speed-up-the-dev-loop` and
`prepare-a-worktree-once-per-lock` are in progress and do not own
the hook's compile; this change does not edit them.
