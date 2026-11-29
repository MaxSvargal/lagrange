## Why

The first loop runs on the 217 loop host (2026-11-28, `pass-the-host-tiers-on-the-loop-host`,
loops f03b3049 and 355c60fe) moved one change in about seven hours, and four of the stops were
the loop's own bookkeeping, not the change:

- A slot goes back to the pool only when `Runner.run/3` returns (`release_slot/1`,
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:470`). A loop whose process died, or that
  `stop` ended from another process, keeps its `<n>.owner` file for good. On 2026-11-28 two of the
  three Lagrange slots on 217 were held this way since 2026-11-19 by loops 3c3580c2 and 82b1be2a
  (`keep-members-pages-behind-sign-in`), with no process and no slot worktree, and
  `fail-a-heavy-run-stopped-by-a-signal` waited behind them; `stop --loop 3c3580c2 --release`
  left the owner file in place. The orchestrator removed both owner files by hand.
- A repair commit with an empty diff (8056ffdbf, `finish_gate` round 2) counted as a repair round,
  and the run parked after two rounds with one real repair.
- The parked finish gate became a person item ("the finish gate failed after 2 repair(s)") although
  a red gate is process: the orchestrator decides retries, repairs and parks.
- The landing merged on the host's local `main` with `pushed=false` (event 997) and said nothing:
  no inbox item named the landed commit that still has to reach the mirror.
- The host had no `phx_new` archive, so `gatehouse_install_phoenix_settings_test` failed only
  there; the toolchain role installs it for `lagrange_toolchain_phx_new_accounts`
  (`packages/lagrange_host/priv/ansible/roles/toolchain/tasks/main.yml:175`), which the loop
  host role leaves empty.

## What Changes

- `stop` returns the stopped loop's slot. At take time a slot whose owner loop has ended, or whose
  loop's recorded OS pid is gone on this host, is returned and taken; the holders a waiting run
  prints are only live loops.
- A repair whose commit changes no file is recorded as `repair_empty` and does not count toward the
  park limit; a second empty repair parks with that reason.
- A finish-gate park opens an orchestrator item, not a person item.
- A landing with `pushed=false` opens an orchestrator item naming the merge commit and the remote
  it has to reach.
- The `loop_host` role defaults `lagrange_toolchain_phx_new_accounts` to the loop owner.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/runner.ex` and its inbox addressing, with tests in
`packages/lagrange_loop/test/lagrange/loop/`; `packages/lagrange_host/priv/ansible/roles/loop_host`
defaults and its role test.
