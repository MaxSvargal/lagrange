## 1. One green prover

- [x] 1.1 Rewrite `deployment/FR-262/S7` in `packages/lagrange_host/test/loop_host_prepush_test.exs` (a failed sha requested again is proved again) and drop the concurrent-runs test that needs the mirror lock, red while `files/lagrange-green` skips a failed sha. Then remove the lock and the failed-marker skip by design D5. Oracle: a covered sha starts no proof; a failed sha requested again is proved; S1 to S6 stay green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green -- the line `[ "$(cut -f1 "$marker" 2>/dev/null)" = "$sha" ] && exit 0` kept; the file passed 38 of 39 and the run without it passed 39 of 39.
  Caught-by: packages/lagrange_host/test/loop_host_prepush_test.exs -- "a failed sha requested again is proved again"

## 2. One loop owner and the Claude account directories

- [x] 2.1 Write `deployment/FR-264/S2` in `packages/lagrange_host/test/host_declaration_test.exs`, red while `LagrangeHost.LoopRows` accepts two rows; then refuse a second row and the owner keys `repos` and `watch` by design D1. Oracle: the refusal names the row and `lagrange_loop_claude_accounts`, and no command runs.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_rows.ex -- `:ok <- owner(accounts, path)` became `:ok <- :ok` in `check/4`; the file passed 25 of 27 and the restored file 27 of 27.
  Caught-by: packages/lagrange_host/test/host_declaration_test.exs -- "a second loop account is refused naming the Claude account rows, and nothing runs" and "the owner row's repos and watch are refused naming where each belongs"
- [x] 2.2 Write `deployment/FR-264/S1` in `packages/lagrange_host/test/loop_host_checkouts_test.exs`, red while the role clones only the row's `repos` and reads `watch` from the account; then make the `loop_host` role clone every repository row for the owner, read `watch` from the repository row, create each Claude account directory 0700, write `accounts` into the profile, install plugins per directory and name the sign-in command. Oracle: the owner holds every clone, the directory exists with mode 0700, the profile names both accounts, and a second converge changes nothing.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- the enable rule read `lagrange_acct.watch` again in place of `lagrange_repo.watch`; the scenario failed (the unit of `demo` stayed off) and the restored file passed.
  Caught-by: packages/lagrange_host/test/loop_host_checkouts_test.exs -- "one owner holds a checkout of every product and a directory per Claude account"
- [x] 2.3 Write `deployment/FR-265/S1` in `packages/lagrange_host/test/loop_host_checkouts_test.exs`, red while the role leaves a former account's units running; then add `tasks/retire.yml` by the migration plan. Oracle: the former account's enabled units are disabled once, a second converge changes nothing, and nothing under its home is removed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/retire.yml -- the `systemctl --user disable --now "$u"` step became `:`; the scenario failed (the former account's units stayed on) and the restored file passed.
  Caught-by: packages/lagrange_host/test/loop_host_checkouts_test.exs -- "the units of a former loop account stop and its clone keeps an unpushed commit"
- [x] 2.4 Move the molecule scenarios `loop_host` and `loop_host_adopt`, the fixture declaration and `LagrangeHost.LoopProbe` to the one-owner declaration. Verify `mix test` in `packages/lagrange_host` passes and the molecule files parse.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_probe.ex -- the unit row read `false` in place of the repository row's `watch`; the file passed 14 of 15 and the restored file 15 of 15.
  Caught-by: packages/lagrange_host/test/host_probe_loop_test.exs -- "an inactive unit warns without watch and fails with it"

## 3. Turns over the pool

- [x] 3.1 Write `coding-loop/FR-140/S5` in `packages/lagrange_loop/test/host_profile_test.exs`, red while `accounts` is refused as an unknown key; then accept and validate `accounts` in `Lagrange.Loop.HostProfile`. Oracle: a well-formed pool loads with expanded directories, and a relative directory, a duplicate or a non-positive `turns` is refused naming the entry.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/host_profile.ex -- `accounts/2` dropped the absolute-directory match and the duplicate-directory test; the file passed 7 of 9 and the restored file 9 of 9.
  Caught-by: packages/lagrange_loop/test/host_profile_test.exs -- "a malformed account refuses the watch, naming accounts, the entry and the file" and "two accounts on one dir refuse, and a well-formed pool reaches status"
- [x] 3.2 Write `coding-loop/FR-240/S1` to S6 in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`, red while no module picks an account; then add `Lagrange.Loop.Accounts`, the try-take and free of `Lagrange.Loop.TurnSlots`, the unset of an environment variable in `Lagrange.Loop.Agent.Cli`, and route the runner's and the reviewer's turns through it by design D3 and D4. Oracle: the fewest-turns unheld account is taken, a resumed session waits for its account, a waiting turn holds no machine slot, a not-signed-in account is held and skipped, and no pool changes nothing.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the pool's environment lost the unset of `CLAUDE_CODE_OAUTH_TOKEN` and `ANTHROPIC_API_KEY`, and separately `candidates/2` ignored the resumed session; the file passed 5 of 7 and the restored file 7 of 7.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/accounts_test.exs -- "two turns at once go to two accounts and carry no token" and "a resumed session waits for its own held account"
- [x] 3.3 Write `coding-loop/FR-013/S6` in `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs`, red while `LimitHold.guard/3` holds the process's default account; then hold the account the turn ran on. Oracle: a refused new session holds `one` and runs again on `two` at once; S1 to S5 stay green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex -- `guard/4` held `account()`, the process's own account, in place of the account the turn ran on; the scenario failed (the refused account never held, the turn kept returning to it) and the restored file passed.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/accounts_test.exs -- "a new session refused for quota holds its account and starts again on the other"

## 4. Several orchestrators

- [x] 4.1 Write `coding-loop/FR-241/S1` to S3 in `packages/lagrange_loop/test/lagrange/loop/claims_test.exs` over a real bare remote, red while the watch ignores claims; then add the `refs/claims/` prefix to `Gatehouse.OpenSpec.IdClaims`, `Lagrange.Loop.Claims`, the watch's claim, wait and release, and `mix lagrange.loop claim|release` by design D7. Oracle: a change another holder claims waits naming the holder, the loop's claim exists before its first turn and refuses a lane's, and it is gone after the loop ends.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the start rule's clause `holder = ctx[:claimed][r.id]` became `holder = false && ctx[:claimed][r.id]`; the file passed 3 of 4 and the restored file 4 of 4.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_test.exs -- "a lane's claim keeps the watch off the change and names the holder"

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
