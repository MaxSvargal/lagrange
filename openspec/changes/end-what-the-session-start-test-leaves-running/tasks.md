## 1. The test ends what it spawns

- [x] 1.1 In `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs`, have the stub record its process group and have `testing/FR-1003/S4` `TERM` each recorded group except the BEAM's own in `on_exit`. Verify: with `flunk/1` injected right after the stamp FIFO is made, a run of S4 leaves no `bash` with a cwd under the package's `tmp/` (`lsof -a -d cwd -c bash | grep gatehouse_openspec/tmp/` is empty 45 seconds later); with the `on_exit` also removed the same run leaves one. Checked on 2026-11-06. {no-behavior: test support only; the evidence is the lsof check above, not a test}

## 2. The held step reaches the stamp in time

- [ ] 2.1 Find why, under a load average near 37, the preparation took more than 30 seconds from `send_line(hold, "go")` to writing the stamp in S4 (three `mix` stub starts and a `ps`), and fix that cause. Verify: S4 passes in `mix test.lanes --full` on a loaded host without a rerun. Oracle: raising the 30 second bound also passes, so the fix must not touch `receive_line/1` or the stub's `read -t 30`.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate end-what-the-session-start-test-leaves-running --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
