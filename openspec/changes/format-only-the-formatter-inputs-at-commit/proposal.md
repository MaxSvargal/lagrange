## Why

The `pre-commit` hook gatehouse ships
(`packages/gatehouse/priv/githooks/pre-commit`, `verification/FR-1101`)
runs `mix format` on every staged `.ex`, `.exs` and `.heex` file with no
unstaged edits and stages the result, including files the project's
`.formatter.exs` does not list in `inputs`. `mix format` given a path
formats it whatever the inputs say. In RESHER the inputs leave out
`openspec/changes/**`, whose contract tests are read-only to agents. A
merge commit stages every file the merged branch brings, so the hook
rewrites those contract tests and the product's read-only gate rejects
the commit. A file the project chose not to format is not the hook's to
change.

The project formatter inputs are in `packages/gatehouse/.formatter.exs:1`, and the hook step is at `packages/gatehouse/priv/githooks/pre-commit:8`.

## What Changes

- The hook formats, checks and stages only the staged files the
  project's formatter inputs match: the files `mix format` with no file
  argument would format, by the root `.formatter.exs` and the formatter
  files its `subdirectories` name.
- Every other staged file is committed byte for byte as staged, with no
  refusal and no line in the hook's output, whether or not it has
  unstaged edits.
- When no staged file is an input, the hook starts no `mix`, as it does
  today when no Elixir file is staged.
- The same rule holds in a merge commit; the hook does not treat
  `MERGE_HEAD` specially for formatting.
- The membership check reads the formatter files without loading the Mix
  project, so it starts no compile and keeps the aim of
  `format-a-commit-without-compiling-the-dev-env`.

## Non-Goals

- Changing which files `mix format` or `mix precommit` check on their
  own; only the commit hook's choice of files changes.
- Skipping formatting in merge commits: an input file a merge brings is
  formatted as in any commit.
- Removing the `--no-compile` handling or the named "plugins not
  compiled" files that `format-a-commit-without-compiling-the-dev-env`
  adds.
- Changing RESHER's `.formatter.exs` or its read-only gate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: a new requirement narrows the files the `pre-commit`
  hook formats under `verification/FR-1101` to the formatter inputs.

## Impact

- `packages/gatehouse/priv/githooks/pre-commit` and a helper beside it
  that answers which staged paths are formatter inputs.
- `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs`
  gains the new scenarios.
- `docs/agents/gates.md` (the "Commit" line on the hook) and
  `packages/gatehouse/CHANGELOG.md`.
- The hook is a protected path: its edit waits for a person or the
  orchestrator under standing permission 3 (a patch that removes a
  false positive and loosens nothing a product relies on).
- Products: every product that installs gatehouse's hooks. RESHER's
  land merges stop touching `openspec/changes/**`.
- Lands after `format-a-commit-without-compiling-the-dev-env`, which
  rewrites the same lines of the hook.
