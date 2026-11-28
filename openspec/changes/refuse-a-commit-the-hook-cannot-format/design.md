## Context

`format-a-commit-without-compiling-the-dev-env` (archived 2026-11-16)
made the hook run `mix format --no-compile`, because the
`Phoenix.LiveView.HTMLFormatter` plugin in `.formatter.exs` made `mix
format` compile every path dependency (91.7 s cold). It chose to commit a
file it could not format as it is and to name it. This change keeps the
first choice and reverses the second.

## Evidence

- `packages/gatehouse/priv/githooks/pre-commit:65` and `:91` collect the
  files whose format failed with "Formatter plugin ... cannot be found";
  `:104` to `:110` print them with "mix compile && mix format formats
  them"; `:113` exits 0.
- The archived change's proposal, "Cause": with an empty build path,
  `mix format --no-compile` "compiled nothing and failed with Formatter
  plugin Phoenix.LiveView.HTMLFormatter cannot be found".
- 2026-11-17, REPORTED by the orchestrator: a product commit hook skipped
  the format step this way when `Phoenix.LiveView.HTMLFormatter` was not
  compiled, and the commit went through with exit 0.
- `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs:163`
  holds the commit-as-is behaviour as a test, which this change turns into
  the refusal of S4.

## Goals / Non-Goals

**Goals:** no commit holds a file the hook could not format; the refusal
says the one command that fixes it.

**Non-Goals:** making the hook compile, or format without a plugin.

## Decisions

### D1. Refuse, and name `mix compile`

Options: (a) refuse every file the plugin cannot be loaded for; (b)
refuse only files whose extension the plugin claims (`.heex`, and `.ex`
with `~H`); (c) keep committing as is with a louder note. Pick (a): the
hook cannot ask the plugin which files it owns without loading it, and a
`.ex` file without `~H` is formatted by the same configuration, so (b)
needs a second parser of the formatter's rules. (c) is the present state.
The refusal prints `pre-commit  the formatter plugin PLUGIN is not
compiled, so the hook cannot format these files:`, one file per line,
then the `fix:` line of `pre_commit.formatter_unloaded`: "run `mix
compile` (the hook starts no compile), then commit again". The index and
the working copy are left as they were.

### D2. Partly staged and fully staged alike

A partly staged file whose check fails this way is refused by the same
message, not by the partly-staged one, since `mix compile` is the first
fix for both.

## Reuse

- The hook's fix lines (`packages/gatehouse/priv/refusal_fixes.tsv`,
  read by `fix-line`): adopted; one row is added.
- The existing refusal of a partly staged file
  (`packages/gatehouse/priv/githooks/pre-commit:74`): adopted as the
  pattern; the new branch refuses with exit 1 the same way.
- `Gatehouse.CommitMsgRepair`'s list of hook refusal keys
  (`packages/gatehouse/test/gatehouse/commit_msg_repair_test.exs:232`):
  the new key joins it.

## Enforcement

`verification/FR-1101/S4` runs the hook in a fixture project whose
`.formatter.exs` names a plugin that is not compiled and asserts the
refusal, the named file, `mix compile` in the fix line, an unchanged
index, and no `_build` created.

## Risks / Trade-offs

- A commit in a fresh product worktree now costs a `mix compile` first.
  That is the build every later gate needs anyway; the hook only moves the
  moment it is asked for to before the commit.

## Open Questions

- Refuse every file the plugin cannot be loaded for, or only the files
  the plugin formats (D1). Pick: every file, naming `mix compile`.
- `verification/FR-1101` is added by the unarchived
  `remove-the-places-agents-get-stuck`, so this MODIFIED waits for that
  archive (`depends_on`). Pick: keep the MODIFIED; the alternative, an
  ADDED requirement that narrows FR-1101, leaves two texts for one hook
  branch.
