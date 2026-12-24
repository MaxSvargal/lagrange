## 1. The test ends what it spawns

- [ ] 1.1 Confirm the `on_exit` that the landing lane added to `testing/FR-1003/S4` ends what the hook leaves running. Verify: with `flunk/1` injected right after the stamp FIFO is made, a run of S4 leaves no `bash` with a cwd under the package's `tmp/` (`lsof -a -d cwd -c bash | grep gatehouse_openspec/tmp/` is empty 45 seconds later); with the `on_exit` also removed the same run leaves one. The landing lane saw both outcomes on 2026-11-06. {no-behavior: test support only; the evidence is the lsof check above, not a test} {tier: standard}

## 2. The held step reaches the stamp in time

- [ ] 2.1 Confirm that S4 no longer loses `go` when the stub opens the hold FIFO late. Verify: with `sleep 3` injected in the stub before `exec 3<>"$STUB_HOLD"`, S4 passes; with the test's previous `send_line/2` (open, write, close) it fails with `receive_line/1` returning `{"", 1}`. The landing lane saw both outcomes on 2026-11-06. Then S4 passes in `mix test.lanes --full` on a loaded host without a retry. {no-behavior: test support only; the evidence is the injected late open above} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate end-what-the-session-start-test-leaves-running --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
