## 1. The bound (`coding-loop/FR-12244`)

- [x] 1.1 Add `Lagrange.Loop.Bounded` and pass every MCP answer, local and over SSH, and the text of `status` through it; add `status --section TITLE`; `packages/lagrange_loop/test/lagrange/loop/bounded_test.exs` holds `coding-loop/FR-12244/S1` to `S4`. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/mcp.ex -- `Lagrange.Loop.Mcp.bounded/2` passes the answer on uncut
  Caught-by: packages/lagrange_loop/test/lagrange/loop/bounded_test.exs -- `coding-loop/FR-12244/S2`, `coding-loop/FR-12244/S3`
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/bounded_test.exs`

## 2. The brief (`coding-loop/FR-196`)

- [x] 2.1 Group the critical, waiting and plan rows of a brief over its cap; edit `packages/lagrange_loop/test/lagrange/loop/orchestrator_test.exs`: `coding-loop/FR-196/S6` expects the cap held and every row counted, where it expected every row whole, and `S9` is new. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- `Lagrange.Loop.Orchestrator.capped/3` skips `share/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_test.exs -- `coding-loop/FR-196/S6`, `coding-loop/FR-196/S9`
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/orchestrator_test.exs`

## 3. The cost gaps (`coding-loop/FR-12245`)

- [x] 3.1 Print the cost gaps as one line with the three largest and the list behind `--gaps`; edit `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`: the case of `coding-loop/FR-2167` asks for the list with `gaps: true` and expects the count in the share line. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- `Lagrange.Loop.Tokens.lines/2` lists the gaps without `gaps: true`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-12245/S1`
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/tokens_test.exs`

## 4. The finish items (`coding-loop/FR-12246`)

- [x] 4.1 Close the `finish:` items of a change archived on main in `Lagrange.Loop.Inbox.withdraw_done/2`; add `coding-loop/FR-12246/S1` to `packages/lagrange_loop/test/lagrange/loop/withdraw_done_on_main_test.exs`. {tokens: 10000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- `Lagrange.Loop.Inbox.withdraw_done/2` does not call `close_archived/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/withdraw_done_on_main_test.exs -- `coding-loop/FR-12246/S1`
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/withdraw_done_on_main_test.exs`

## 5. Gates and the live check

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.check` and `openspec validate bound-what-the-loop-puts-into-a-context --strict`. Verify each exits 0. {tokens: 5000} {tier: gate}
- [x] 5.2 {needs: person} {no-behavior: a live reading} After the platform is on host 178, the orchestrator reads `mix lagrange.loop brief --orchestrator | wc -c` (at most 8,192 and the lines outside the body) and `mix lagrange.loop status | wc -c` (at most 16,385) on the RESHER loop, and records both in `docs/agents/measurements.md`. {after: 4.1} {tokens: 5000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
