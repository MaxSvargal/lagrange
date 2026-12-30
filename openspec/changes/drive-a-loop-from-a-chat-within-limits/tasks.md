## 1. Remote

- [x] 1.1 Add `run --detach` and `stop`, with the stop taking effect between steps; verify `coding-loop/FR-008/S1` and `S2`; oracle: a stop that kills the process mid-turn leaves the run unresumable and fails S2.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_unit_success_test.exs test/lagrange/loop/stop_test.exs`.
  As built: `run --unit` and `stop --loop ID` (`scr/003-run-starts-a-unit-and-stop-is-at-once.md`); S2 is `coding-loop/FR-395/S1`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:4271 -- `systemd-run` with `--scope`, so the unit is a child of the terminal that ran it
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_unit_success_test.exs:73 -- "a run with --unit starts the loop the watch's way" read `--scope` in the call
- [x] 1.2 Add `mix lagrange.loop mcp`, a stdio server with `Lagrange.Engine.Mcp`'s conventions, its tools calling the same functions as the commands, `--by orchestrator` on the deciding commands with the actor in each run event, and a presence row per live server; verify `coding-loop/FR-009/S1`, `S2` and `S3`; oracle: naming the product's project MCP settings in the coder's `:mcp_config` lets the coder list the answer tool and fails S2, and a presence row with no liveness check still shows an orchestrator after S3's close.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/mcp_server_test.exs` (5 tests); `mix lagrange.loop mcp` answers `initialize` and `tools/list` on standard input and output. Built with the engine's conventions, not on its module: `scr/001-the-engine-mcp-answers-only-a-granted-token.md`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/mcp.ex -- `alive?/1` answered true for every row, a presence row with no liveness check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/mcp_server_test.exs:167 -- "the orchestrator's presence and acts" still saw a row after the server was killed
  Fault-injection: packages/lagrange_loop/test/lagrange/loop/mcp_server_test.exs:127 -- the coder's arguments without `--strict-mcp-config`, so its session reads the worktree's project MCP settings (`lib/lagrange/loop/agent/cli.ex` is a protected path the agent cannot edit)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/mcp_server_test.exs:121 -- "a coder cannot answer its own ask" listed `mcp__lagrange-loop__answer`
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/mcp.ex -- tool calls recorded on the `cli` surface
  Caught-by: packages/lagrange_loop/test/lagrange/loop/mcp_server_test.exs:80 -- "a chat answers an ask" found no `ann mcp: answer` act
- [x] 1.3 Run `on_wait` for items addressed to the person with the run and the reason as JSON on standard input, logging a failure as a run event; verify `coding-loop/FR-010/S1` and `S2`; oracle: raising on a non-zero exit stops the loop and fails S2.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/on_wait_test.exs` (2 tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:5752 -- the park of a change request without `Inbox.tell_person`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/on_wait_test.exs:27 -- "a change request reaches the person" found no kept input; "a broken notifier does not stop the loop" found no `on_wait_failed`
- [x] 1.4 Add the inbox to `status` and the `inbox` command with `--for` and `--wait`: each waiting item with its addressee, reason and evidence path, oldest first, the same reason and evidence in the `on_wait` input; verify `coding-loop/FR-037/S1`, `S2` and `S3`; oracle: building the `on_wait` input apart from the inbox item drops S1's reason from one of them.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/inbox_test.exs` (5 tests).
  As built: S3 is `coding-loop/FR-035/S3` of the reviewer's change (`scr/004-two-scenarios-belong-to-the-reviewer-change.md`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:747 -- `on_wait` sent a reason of its own, not the item's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_test.exs:42 -- "an escalated change request" kept another reason than the inbox shows
- [x] 1.5 Write `coding-loop/FR-054/S1` to `S5` first with a scripted CLI and an `on_wait` that keeps its input, then add the addressee table computed by the runner from each item's kind and fields, the orchestrator's queue, notices, `escalate`, the refusal of `--by orchestrator` on a person's item, and the rule that a queued item holds only its run or change; verify S1 to S5, and that `coding-loop/FR-010/S1` still passes; oracle: deciding the addressee from the caller's `--by` instead of the item's kind lets S3's accept through, and holding the watch while orchestrator items are queued fails S5.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/inbox_test.exs test/lagrange/loop/item_decision_test.exs test/lagrange/loop/on_wait_test.exs`.
  As built: S3 asks for `decide`, the act that exists (`scr/004-two-scenarios-belong-to-the-reviewer-change.md`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex:441 -- the refusal of `--by orchestrator` no longer reads the item's addressee
  Caught-by: packages/lagrange_loop/test/lagrange/loop/item_decision_test.exs:201 -- "an invalid act does not win" (S3) raised nothing
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex:169 -- `escalate` tells nobody
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_test.exs:132 -- "the orchestrator escalates with its reason" (S4) kept no `on_wait` input

## 2. Limits

- [x] 2.1 Record the harness's usage-limit and rate-limit `result` events from a real run as fixtures, and classify them in `Cli.Events` as refused for `:quota` and `:rate_limit` with the reset time; verify `model-access/FR-066/S1` and `S2`; check on the recording whether the harness retries a usage limit past `no_output_deadline_ms/0`, and if it does, read the limit from the stream before the deadline; oracle: matching only `API Error: NNN`, as `result_refusal/1` does now, classifies S1 as a success.
  Verify: `usage_limit_test.exs` of `packages/lagrange_model_access` (S1, S2), on lines written from the harness's own texts.
  Moved: the recording of a real limit, and whether the harness retries past `no_output_deadline_ms/0`, to task 115.1 of `verify-finished-changes-on-their-hosts`.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/cli/events.ex:740 -- `UsageLimit.refusal` replaced by `:not_a_refusal`, so an unmarked limit line is an answer
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/cli/usage_limit_test.exs:32 -- "a usage limit with a reset time is refused for quota until then" and two more read a success
- [x] 2.2 Add holds (target, reason, setter, lift) listed in `status`, and `pause` and `resume` with `LOOP` and `--all`, taking effect between steps like `stop`, keeping the loop's process, and `resume` refusing an agent actor; verify `coding-loop/FR-011/S1` to `S4`; oracle: resuming without reading `GATEHOUSE_ACTOR` lifts S4's pause.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pause_test.exs` (1 test).
  As built: a hold names a repository, a change or a provider; S1 and S2 are `coding-loop/FR-12296/S1` and `S4`, and S3 is gone (`scr/005-a-pause-names-a-repository-a-change-or-a-provider.md`).
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:251 -- `resume` without `not_an_agent!`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pause_test.exs:21 -- "an agent resumes" (S4) raised nothing
- [x] 2.3 Add `limits` with the turns-at-once limit, a row of the loop's database checked before a turn starts, counted by the loop itself, not by `concurrent_run_cap`, an Oban queue `limit` or `stage_cap`; verify `coding-loop/FR-012/S1` and `S3`; oracle: checking the limit inside a turn cuts it short and fails S3.
  Verify: `cd packages/lagrange_loop && mix test test/host_profile_test.exs test/lagrange/loop/provider_limits_test.exs`.
  As built: `limits --turns` counts loops, `lanes:` counts turns, and `status` names what a waiting turn waits on (`scr/006-limits-counts-loops-and-lanes-count-turns.md`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex:521 -- the machine's slot taken with 99 lanes
  Caught-by: packages/lagrange_loop/test/host_profile_test.exs:115 -- "a profile's lanes replace the loop: lanes on that host" (S1): the second loop never waited
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex:944 -- the wait of a turn is not read
  Caught-by: packages/lagrange_loop/test/host_profile_test.exs:120 -- the same test: `status` showed the waiting loop as only `running`
- [x] 2.4 Turn a `:rate_limit` or `:quota` refusal into a machine-wide hold until the reset time or `limit_wait`, outside the repair bound, with a notice for the orchestrator, then resume the refused session; verify `coding-loop/FR-013/S1`, `S2` and `S3`; oracle: treating the refusal as a failed check spends a repair and fails S1.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/subscription_limit_test.exs` (15 tests).
  As built: a `:quota` moves to the next provider when it names no reset, or one past `switch_after`, and waits otherwise (`scr/002-a-quota-holds-the-whole-account-and-never-moves-the-batch.md`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex:423 -- the hold of an account not read when a turn takes one
  Caught-by: packages/lagrange_loop/test/lagrange/loop/subscription_limit_test.exs:138 -- "a second loop on the account starts no session before the reset and parks at once" (S2) ran a session and converged
- [x] 2.5 Decide commands one at a time per run in the loop's database, refuse a late answer and a second start, and log each command's source; verify `coding-loop/FR-014/S1` and `S2`; oracle: deciding an answer without the row lock resumes the coder twice and fails S1.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/dispatchers_test.exs` (2 tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex:606 -- the item read without `Ash.Query.lock(:for_update)`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/dispatchers_test.exs:65 -- "two answers at once" decided one question twice

## 3. Gates

- [x] 3.1 Run `openspec validate drive-a-loop-from-a-chat-within-limits --strict`, `mix gatehouse.openspec.check`, `mix gatehouse.step source_rules,format` and the test files of `contract.yaml`. {no-behavior: gate runs}
  Verified: on 2026-12-30 strict validation passed, the check ended `openspec: clean`, `source_rules`, `format` and `proposal_checks` passed, and the files of `packages/lagrange_loop` passed (113 of 115, and the two reds of main, in `mcp_server_test.exs` and `stop_test.exs`, passed once fixed). `mix precommit` did not run on the Mac.
