## Why

Two guards refuse work that is correct, and agents spend turns working
around them. The failure catalog of 2026-11-13 counts 78 denials by the
protected-path shell parser (kind 13): 21 crashes of its awk regex
("nonterminated character class", from a `\[` in a command), 22 targets
in a directory it could not resolve or that was computed, 17 inline code,
18 path text. The same parser refused a write to this session's own
scratch directory on 2026-11-13 because the path was in a variable. Kind 15
counts 53 ledger rows and 15 tool errors for a subject over 72 characters,
and 18 amends to fix them: `commit-msg-repair` (`verification/FR-1100`)
rewraps the body but leaves an overlong subject for the check to refuse.
Agents also misuse the harness (kind 14: 277 errors, among them subagents
calling session tools they do not have) and write zsh-unsafe commands
(kind 17: 82 errors, unquoted `===` and `--include=*.ex`).

The parser that crashes is RESHER's `.claude/hooks/protected_paths.sh` with
`shell_writes.awk`, a product file only an SCR changes. The Lagrange plugin
(`packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`) has no
protected-path guard of its own, so each product writes one.

## What Changes

- **An overlong subject is folded** (`verification/FR-1208`).
  `commit-msg-repair` cuts a subject over 72 characters at the last word
  boundary that leaves room for " ...", and moves the rest to the first
  body line after "...", above the body as typed. A subject with no space
  to cut at is left for the check.
- **A plugin protected-path guard that does not crash**
  (`verification/FR-1209`). A PreToolUse guard for Bash in the
  `gatehouse_openspec` plugin reads the repository's `readonly:` paths,
  splits the command into shell words without building any regex from its
  text, resolves write targets against the working directory, and denies
  only a target under a read-only path. A target it cannot resolve is
  denied only when its text names a read-only path. Products adopt it in
  place of their own; RESHER through its own SCR.
- **Two lines in the lane protocol skill**: a subagent waits with Monitor
  and does not call session tools; patterns with `*`, `=` or `[` are quoted
  for zsh.

## Non-Goals

- Changing the read-only list of any product or loosening it.
- Editing RESHER's hooks; RESHER writes its SCR to adopt the plugin guard.
- Changing the 72-character limit or the body rewrap.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1208` (subject fold),
  `verification/FR-1209` (protected-path guard).

## Impact

- gatehouse: `priv/githooks/commit-msg-repair` and its test.
- gatehouse_openspec: a `protected-paths` hook in the plugin's
  `hooks.json`, its tokenizer, and the `lagrange-lane-protocol` skill text.
