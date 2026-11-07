## Why

The lanes of 2026-11-05 lost time to the agent harness's hooks, Lagrange's
own and other plugins' (debt register 81, 82):

- **A path guard read path text anywhere in a command.** A
  protected-paths `PreToolUse` hook refused read-only `ls` and `cat`
  commands because a protected path, or a verb inside a longer word,
  appeared in the command text. On the same day a lane's file write was
  refused because its text quoted a command name the guard watches. A
  guard on command text cannot tell a read from a write.
- **Commit hooks grade the session's checkout, not the commit's.**
  gatehouse_openspec's `precommit.sh` takes the directory from the tool
  input's `cwd` and ignores `git -C DIR`. A lane whose session opened in
  another repository and commits with `git -C` to a Lagrange worktree is
  graded in the wrong checkout, or not at all when that checkout has no
  `.gatehouse.exs`. Other Elixir plugins' hooks do the same unless the
  command holds exactly one `git -C`.
- **The post-edit test ignores the checkout's deps.** `scoped-tests.sh`
  runs `mix test` with the hook's own environment, so a lane that runs
  its checkout with `MIX_DEPS_PATH` gets a hook that compiles another
  deps tree or fails to find one.
- The full gate on every recording commit (about 10 minutes) is
  covered by `testing/FR-1033` in the approved
  `hand-back-a-lane-after-a-trial-merge` (task 3.2) and is not repeated
  here.

## What Changes

- gatehouse_openspec's commit hook grades each repository the command's
  `git` invocation names: its `-C` options, else the tool input's
  `cwd` (`verification/FR-1050`).
- The post-edit test runs with the deps and build paths the checkout's
  preparation recorded (`verification/FR-1051`).
- Lagrange ships no hook that guards paths by command text: the
  `readonly` step over the diff is the path guard. `mix
  gatehouse.hooks.check` runs the `Bash` hooks a session would run over
  a fixed corpus of read-only commands and names a hook that refuses
  one, and `docs/agents/conventions.md` states the workarounds for a
  third-party hook (`verification/FR-1052`).

## Non-Goals

- Editing another plugin or product's hooks. The check names the hook;
  its owner fixes it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1050` to `verification/FR-1052`.

## Impact

- `gatehouse_openspec`: `priv/claude_plugin/scripts/precommit.sh`,
  `scoped-tests.sh`, `session-start.sh` (the stamp records the paths),
  and `mix gatehouse.hooks.check`.
- `docs/agents/conventions.md`: a section on hooks from other plugins.

## Consumers

- Every lane and loop session that commits with `git -C`, and every
  product that installs the plugin.
