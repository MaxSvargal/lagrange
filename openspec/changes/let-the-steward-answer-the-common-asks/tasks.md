## 1. Steward ask rules (coding-loop/FR-1653 to FR-1656)

- [x] 1.1 Test first: `coding-loop/FR-1653/S1`, `S2`, `coding-loop/FR-1654/S1`, `coding-loop/FR-1655/S1` and `coding-loop/FR-1656/S1` in `packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs`, red on the base, which has no `Lagrange.Loop.Steward.AskRules`, no `:close` action and no promotion. Then `packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex`, the rule gate, trial and promotion in `steward.ex` (design D1 to D4), `answers_per_day` and the per-run count in `steward/budget.ex`, `:close` and `rule:` in `steward/policy.ex`, `close/3` in `steward/actions.ex`, `steward/shadow.ex` and the test fake, and `Decide` in `steward/host_actions.ex` (design D5).
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/steward_ask_rules_test.exs --max-cases 2`, on 178 through `precommit`.
  Built in 1a6e4cf2b4 (`Steward.AskRules`, `rule_gate/4`, `trial?/3`, `Budget` caps, `:close`, `HostActions.close/3` through `Decide` and `Inbox.withdraw_run/3`). Verify: deferred to the orchestrator's end-of-batch gate (operator mode, no tests run).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex -- `overflow` continues whatever the estimate
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs:71 -- "each rule answers its own kind of ask, and only it"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- `rule_gate/4` drops the `open?/2` check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs:136 -- "a live rule answers each open ask once, never a closed one, within its caps"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- `trial?/3` is false, a rule entry is live at once
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs:178 -- "a rule entry decides in shadow first, goes live after, and a changed entry starts over"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex -- `run_root/2` always takes the steward's checkout
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs:230 -- "an answer and a close decide the run in the ask's own repository"
- [ ] 1.2 After the lane lands, the orchestrator adds the policy rows of the proposal to `lagrange_steward_policy` in dev-server-host, converges `loop_host` on 130, and records under this task the first `promoted` digest entry of each rule. {no-behavior: host inventory and one observed promotion}
- [x] 1.3 Test first: `coding-loop/FR-1653/S3` in the same file (SCR-001), red while a pass asks the database for a closed ask. Then drop the asks that are not open before their hold and caps are read. MEASURED 2026-12-29 on the loop host: a stream of 21448 rows with 6302 asks, 49 of them open, 5 rule entries per repository; the pass still ran after 11 minutes, 365 CPU s. {after: 1.1} {tokens: 25000}
  Verify: `mix test test/lagrange/loop/steward_ask_rules_test.exs` in `packages/lagrange_loop`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- a live pass keeps the closed asks among its candidates
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs -- "closed asks cost a pass no read of the database"

## 2. Sign-in versus quota (coding-loop/FR-1657, FR-1658)

- [x] 2.1 Test first: `coding-loop/FR-1657/S1`, `S2` and `coding-loop/FR-1658/S1` in `packages/lagrange_loop/test/lagrange/loop/account_state_test.exs`, red on the base, which has no `Lagrange.Loop.AccountState`. Then `account_state.ex` (design D6), the sign-in filter in `accounts.ex`, the `no_sign_in` and `quota` states in `preflight.ex` and `runner.ex`, and the account alerts in `health_pass.ex`.
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/account_state_test.exs --max-cases 2`, on 178 through `precommit`.
  Built in 1a6e4cf2b4, the quota read's sign-in filter moved into the query by 85aad43ef9 (`AccountState.sign_in/1`, `quota/1`, the pool filter, the preflight states, the account alerts). Verify: deferred to the orchestrator's end-of-batch gate (operator mode, no tests run).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- `attempt/4` takes from every candidate, signed in or not
  Caught-by: packages/lagrange_loop/test/lagrange/loop/account_state_test.exs:77 -- "an account directory with no sign-in takes no turn until it is signed in"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/account_state.ex -- `quota/1` keeps the sign-in holds
  Caught-by: packages/lagrange_loop/test/lagrange/loop/account_state_test.exs:95 -- "the start tells an account with no sign-in from one whose quota is spent"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- one `account:` key for both states
  Caught-by: packages/lagrange_loop/test/lagrange/loop/account_state_test.exs:129 -- "the health pass raises one alert for no sign-in and another for a spent quota"
- [ ] 2.2 After the lane lands, the orchestrator records under this task the `account:no_sign_in:` alert of the RESHER dev2 account directory, or its sign-in. {no-behavior: one observed alert} {tier: standard}

## 3. Worktree sweep and disk floor (deployment/FR-1622, coding-loop/FR-1659)

- [x] 3.1 Test first: `deployment/FR-1622/S1`, `S2` and `coding-loop/FR-1659/S1` in `packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs`, and `deployment/FR-1622/S3` in `packages/lagrange_host/test/loop_host_seat_prune_test.exs`, red on the base, which has no `Lagrange.Loop.WorktreeSweep`, no `sweep` verb and no sweep timer. Then `worktree_sweep.ex` (design D7), the `sweep` verb and `health --disk` in `mix/tasks/lagrange.loop.ex`, the disk check in `health_pass.ex`, and the role's `tasks/worktree_sweep.yml`, `templates/lagrange-worktree-sweep.service.j2`, `templates/lagrange-worktree-sweep.timer.j2`, its include in `tasks/account.yml`, the defaults and `--disk` in `templates/lagrange-health.service.j2`.
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/worktree_sweep_test.exs --max-cases 2` and `cd packages/lagrange_host && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/loop_host_seat_prune_test.exs --max-cases 2`, on 178 through `precommit`.
  Built in 1a6e4cf2b4 (`WorktreeSweep.run/2`, the `sweep` verb, `health --disk`, the role's sweep timer and service). Verify: deferred to the orchestrator's end-of-batch gate (operator mode, no tests run).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree_sweep.ex -- `why_kept/5` ignores the busy working directories
  Caught-by: packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs:43 -- "a quiet worktree loses only its _build and deps; a busy, held, recent or kept one keeps them"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree_sweep.ex -- `drop/1` follows a linked cache with `File.rm_rf/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs:78 -- "a dry run drops nothing and a linked cache is removed as a link, its target kept"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the disk floor compares used share instead of free share
  Caught-by: packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs:98 -- "the health pass alerts on a path under its disk floor and not on one above it"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/worktree_sweep.yml -- the wants link is not made
  Caught-by: packages/lagrange_host/test/loop_host_seat_prune_test.exs:213 -- "the converge installs the worktree sweep's timer over the lane, train and loop roots"
- [ ] 3.2 After the lane lands and `loop_host` converges on 130, the orchestrator drops `~/lanes/.lanesweep.sh` from its lane launcher and records under this task the first sweep's summary line. {no-behavior: host converge and one observed sweep} {tier: standard}

## 4. A heavy check on a seat (coding-loop/FR-10016)

- [x] 4.1 Test first: `coding-loop/FR-10016/S1` in `packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs`, red on the base, which has no `heavy_seat` rule and whose policy refuses one. Then the `heavy_seat` rule in `steward/ask_rules.ex` (design D8) and its row in the proposal's policy rows.
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs,...` on the lane head: exit 0, 22 passed in `lagrange_loop` (watch_orphan, watch_orphan_resume, steward_ask_rules) and 15 in `lagrange_host` (loop_host_operator); on the base the test fails (7 of 8 passed, the heavy_seat test red).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex:155 -- the rule dropped its check of the acts a person keeps (`@not_heavy`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs:143 -- "a heavy check on a seat is authorised by standing rule, nothing else is" (the converge and sudo asks were answered)

## 5. The lane answer route (deployment/FR-9177)

- [x] 5.1 Test first: `deployment/FR-9177/S1` and `S2` in `packages/lagrange_host/test/loop_host_operator_test.exs`, red on the base, whose wrapper runs any verb for any caller and whose role has no lane answerers. Then `LANES` in `lagrange-loopops` and its settings, the wrapper tasks moved from `tasks/operator.yml` to `tasks/loopops.yml`, `tasks/lane_answer.yml`, `templates/lane-answer.sudoers.j2`, the includes in `tasks/main.yml` and `lagrange_loop_lane_answerers` in the defaults (design D9).
  Verify: the same run: exit 0, 22 passed in `lagrange_loop` (watch_orphan, watch_orphan_resume, steward_ask_rules) and 15 in `lagrange_host` (loop_host_operator); on the base 13 of 15 passed, "a lane account runs nothing but status, inbox and answer" and the role test red; a lane's own answer already ran on the base.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-loopops:33 -- the wrapper skipped its lane check (`if false`)
  Caught-by: packages/lagrange_host/test/loop_host_operator_test.exs:199 -- "a lane account runs nothing but status, inbox and answer"
