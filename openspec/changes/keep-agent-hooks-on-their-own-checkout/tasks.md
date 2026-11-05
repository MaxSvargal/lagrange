## 1. Commit hook

- [x] 1.1 Write `verification/FR-1050/S1` to `S3` first over fixture checkouts and a stub gate, then make `precommit.sh` find each `git ... commit` invocation's directory from its `-C` options in order, else the tool input's `cwd`, and grade each such checkout; verify S1 to S3, and that the existing plugin tests in `packages/gatehouse_openspec/test/claude_plugin_test.exs` still pass; oracle: taking the directory from `cwd` alone, as the hook does now, passes S1 and fails S2, and applying only the last `-C` grades `w` instead of `R/w` in S3.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_commit_dir_test.exs test/claude_plugin_test.exs test/claude_plugin/background_gate_test.exs` 37 of 37; on the old hook S3 and three more of the new file failed. `commit_dirs` in `gate-lib.sh` serves `precommit.sh` and `background-gate.sh` both. Ignoring every `-C` fails S1, S2 and S3 (2 of 8 pass).
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-lib.sh -- each -C resolved from the cwd, not the directory before it, so only the last -C applies
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_commit_dir_test.exs:78 -- "verification/FR-1050/S3 chained -C options apply in order"

## 2. Post-edit deps

- [x] 2.1 Write `verification/FR-1051/S1` and `S2` first with a `mix` stub on `PATH`, then record `MIX_DEPS_PATH` and `MIX_BUILD_PATH` in the stamp `session-start.sh` writes and export them in `scoped-tests.sh` from the edited file's checkout's stamp; verify S1 and S2, and that `testing/FR-1003`'s session-start scenarios still pass; oracle: reading the paths from the hook's own environment, as now, runs S1's stub without `MIX_DEPS_PATH`.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_scoped_tests_test.exs test/claude_plugin_session_start_test.exs test/claude_plugin/session_mismatch_test.exs test/claude_plugin_test.exs` 38 of 38, three runs; on the old hooks S1 and three more of the new file failed and S2 passed. The stamp's first line stays `<lock hash> <env>`, so `Ops.Lanes` and `testing/FR-1003` read it as before; the session-start test now clears the two paths so the runner's own do not reach its stamp.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh -- the stamp is never read, so the test runs with the hook's own environment
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_scoped_tests_test.exs:71 -- "verification/FR-1051/S1 a recorded deps path"

## 3. Path guards

- [x] 3.1 Write `verification/FR-1052/S1` and `S2` first over fixture settings, then add `mix gatehouse.hooks.check` reading the project's `.claude/settings.json` and `.claude/settings.local.json`, the user's settings and the enabled plugins' `hooks.json`, running each `Bash` `PreToolUse` hook on the corpus with a 10 s bound; verify S1 and S2; oracle: reading only the project's settings misses a plugin hook, so a variant of S2 that moves the refusing hook into a fixture plugin passes.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/hooks_check_test.exs` 7 of 7: S1 installs this package as the fixture user's plugin and runs its own `precommit.sh`; the plugin variant of S2, a JSON deny from the user's settings, a hook for another tool, a plugin the local settings disable and a hook past the bound are covered too. On this repository `mix gatehouse.hooks.check` names the third-party `elixir@elixir` `pre-commit.sh`, which gives no answer within 10 s on `grep -rn 'git commit' docs`, and leaves no process behind.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/hooks_check.ex -- hooks/2 returns the settings' hooks only, never the enabled plugins'
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/hooks_check_test.exs:106 -- "a refusing hook in an enabled plugin is named with the plugin"
- [x] 3.2 Add a "Hooks from other plugins" section to `docs/agents/conventions.md` with the workarounds of design D5 and the command that names an offending hook; verify `rg -n "gatehouse.hooks.check" docs/agents/conventions.md` finds it and `mix docs.rules` passes; oracle: a section without the command leaves the rule unenforced and `docs.rules` counts it.
  Verify: `rg -n "gatehouse.hooks.check" docs/agents/conventions.md` finds lines 276 and 281; `mix docs.rules` exits 0 with "every rule names its check; 53 rules, 38 unenforced (ceiling 38)". The rule count goes to 53 and the doc's byte row to 16457 in this commit.
  Fault-injection: docs/agents/conventions.md -- the section's `(check: ...)` citation of the task removed
  Caught-by: `mix docs.rules` -- "docs/agents/conventions.md:274: a rule with neither `(check: <step or path>)` nor `(unenforced)`"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-agent-hooks-on-their-own-checkout --strict`.
  {no-behavior: runs the gates over the change's commits}
  Verify: `mix precommit` exits 0, with the warnings the base carries; `mix gatehouse.openspec.ids` prints "id collisions: 0"; `openspec validate keep-agent-hooks-on-their-own-checkout --strict` prints "Change 'keep-agent-hooks-on-their-own-checkout' is valid".
