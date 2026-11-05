## 1. Commit hook

- [ ] 1.1 Write `verification/FR-1050/S1` to `S3` first over fixture checkouts and a stub gate, then make `precommit.sh` find each `git ... commit` invocation's directory from its `-C` options in order, else the tool input's `cwd`, and grade each such checkout; verify S1 to S3, and that the existing plugin tests in `packages/gatehouse_openspec/test/claude_plugin_test.exs` still pass; oracle: taking the directory from `cwd` alone, as the hook does now, passes S1 and fails S2, and applying only the last `-C` grades `w` instead of `R/w` in S3.

## 2. Post-edit deps

- [ ] 2.1 Write `verification/FR-1051/S1` and `S2` first with a `mix` stub on `PATH`, then record `MIX_DEPS_PATH` and `MIX_BUILD_PATH` in the stamp `session-start.sh` writes and export them in `scoped-tests.sh` from the edited file's checkout's stamp; verify S1 and S2, and that `testing/FR-1003`'s session-start scenarios still pass; oracle: reading the paths from the hook's own environment, as now, runs S1's stub without `MIX_DEPS_PATH`.

## 3. Path guards

- [ ] 3.1 Write `verification/FR-1052/S1` and `S2` first over fixture settings, then add `mix gatehouse.hooks.check` reading the project's `.claude/settings.json` and `.claude/settings.local.json`, the user's settings and the enabled plugins' `hooks.json`, running each `Bash` `PreToolUse` hook on the corpus with a 10 s bound; verify S1 and S2; oracle: reading only the project's settings misses a plugin hook, so a variant of S2 that moves the refusing hook into a fixture plugin passes.
- [ ] 3.2 Add a "Hooks from other plugins" section to `docs/agents/conventions.md` with the workarounds of design D5 and the command that names an offending hook; verify `rg -n "gatehouse.hooks.check" docs/agents/conventions.md` finds it and `mix docs.rules` passes; oracle: a section without the command leaves the rule unenforced and `docs.rules` counts it.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-agent-hooks-on-their-own-checkout --strict`.
