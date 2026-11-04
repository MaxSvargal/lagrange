## 1. Install

- [x] 1.1 Make `mix gatehouse.install` add `gatehouse.githooks` to `setup` and run it, keeping a foreign `core.hooksPath`; verify `testing/FR-1002/S1` and `S2`.
      Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.install.ex -- without the `setup` alias entry and the `Igniter.add_task("gatehouse.githooks")` line, as before this change
      Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs -- "testing/FR-1002/S1 a fresh install points the hooks and adds them to setup"

## 2. Session hook

- [x] 2.1 Add `scripts/session-start.sh` and its `SessionStart` entry in `hooks.json`, finding the checkout from the input's `cwd`; verify `testing/FR-1003/S1`; oracle: with `$CLAUDE_PROJECT_DIR` set to another checkout, that checkout is untouched.
      Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the checkout taken from `$CLAUDE_PROJECT_DIR` ahead of the input's `cwd`
      Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "testing/FR-1003/S1 a fresh linked worktree is prepared, not the main checkout"
- [x] 2.2 Warn without blocking on a failed step, naming the checkout and the step, and declare the hook's five-minute timeout in `hooks.json`; verify `testing/FR-1003/S2` and `S4`.
      Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- a failed step treated as passed (`&& false` on the step's test)
      Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "testing/FR-1003/S2 a failed deps.get starts the session and names it"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate prepare-the-checkout-a-session-opens --strict`.
