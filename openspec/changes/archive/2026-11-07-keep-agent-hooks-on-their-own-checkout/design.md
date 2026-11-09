## Context

A Claude Code hook sees the tool input (the command text and the
session's `cwd`), never what the command will do. The plugin's commit
hook therefore has to parse the command for the one thing it needs, the
directory git commits in. A path guard has no such narrow question: to
know whether a command writes a path it would have to run a shell
parser over every Bash call. The diff, by contrast, is exact: the
`readonly` step reads what changed.

## Decisions

- **D1. Resolve `-C` as git does.** Each `-C` is relative to the
  previous one; the last result is where git runs. Only the `git`
  invocations whose subcommand is `commit` count, so `git -C X log &&
  git commit` grades `cwd`, not X. A command with two commits grades
  both checkouts. Alternative: refuse any command with more than one
  `-C` (rejected: it moves the parsing burden to every lane and is the
  failure other plugins show).
- **D2. A commit into an ungated directory passes.** The hook grades
  Lagrange-style checkouts only; it never falls back to `cwd` for a
  commit whose `-C` names somewhere else.
- **D3. The stamp is the record of the checkout's environment.**
  `session-start.sh` already writes `_build/gatehouse_prepared` with the
  lock hash and `MIX_ENV`; it adds `MIX_DEPS_PATH` and
  `MIX_BUILD_PATH`. The post-edit hook reads the stamp of the edited
  file's checkout. A checkout with no stamp keeps the hook's own
  environment, which is today's behaviour.
- **D4. No text guard; a check instead.** Lagrange keeps the diff-based
  `readonly` step as its only path guard (it already sees exactly what
  was written). For hooks Lagrange does not own, `mix
  gatehouse.hooks.check` runs them on a corpus of harmless read-only
  inputs; it runs the same commands the harness would run on every Bash
  call, bounded at 10 s each, so it adds no new trust. Alternative: a
  documented workaround only (rejected alone: it is unenforced and the
  same hook bit three lanes; it stays as the second half).
- **D5. The documented workarounds.** For a third-party hook the check
  names: read a protected path with the Read tool instead of Bash; commit
  with exactly one `git -C` naming the checkout, never `cd X && git
  commit`; write a file whose text quotes a guarded command with the
  Write tool, not a heredoc; run a lane in a worktree prepared with its
  own `deps/` (`testing/FR-1028`) rather than a shared `MIX_DEPS_PATH`.
- **D6. The 10-minute full gate per commit is out of scope.**
  `testing/FR-1033` moves the gate beside the agent; this change only
  makes sure whatever runs grades the right checkout.

## Risks / Trade-offs

- **Shell parsing in a hook is approximate.** The hook splits on shell
  separators and reads `git` words; quoting tricks can hide a commit.
  The `readonly` step and the background gate still grade the made
  commit, so a hidden commit is caught later, never accepted.

## Open Questions

None; D1 to D6 record the planner's decisions.
