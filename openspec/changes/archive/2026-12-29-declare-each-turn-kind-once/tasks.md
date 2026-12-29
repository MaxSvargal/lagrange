## 1. Record today's requests

- [x] 1.1 {no-behavior: test fixtures recorded from the current code; no lib change} {tier: standard} {tokens: 30000} Before moving any code, record the request (prompt, model entry, tools, schema) that each of `first`, `next`, `continue`, `repair`, `restart`, `escalate`, `blocked`, `answer`, `rewrite`, `merge`, `conflict`, `plan_split` and `review` sends for one fixture task. Use the fake agent of `packages/lagrange_loop/test/support/`, and write the recordings to `packages/lagrange_loop/test/fixtures/turn_requests/`.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/turn_requests_test.exs` green.

## 2. The behaviour and its dispatch (`coding-loop/FR-2179`)

- [x] 2.1 {tier: deep} {tokens: 60000} Write `coding-loop/FR-2179/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/turn_test.exs`. Then add `Lagrange.Loop.Turn` (the six callbacks and `run/4`, which holds the spend, idle-round and soft walls, the account slot and the launch window moved out of `turn/4` and `launch/4`) and `Lagrange.Loop.Turn.Registry` with its start-time check. Add `turn_kinds:` to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and the `kind` field to `turn` events.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn.ex -- the spend wall applied only when the entry is the coder's.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_test.exs -- `coding-loop/FR-2179/S3` (the rewrite turn runs past `session_tokens`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/registry.ex -- `next/2` targets not checked at start.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_test.exs -- `coding-loop/FR-2179/S2` (the loop picks a task).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/turn_test.exs` green.

## 3. Migrate the kinds (`coding-loop/FR-2180`)

- [x] 3.1 {tier: deep} {tokens: 80000} Write `coding-loop/FR-2180/S1` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/turn_requests_test.exs` against the recordings of 1.1. Then move `first`, `next`, `continue`, `repair`, `restart`, `escalate`, `blocked`, `answer` and `rewrite` into modules under `packages/lagrange_loop/lib/lagrange/loop/turn/`, and route their calls in the runner and its split modules through `Turn.run/4`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/restart.ex -- the restart launched on the session's entry, not the fallback entry.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_requests_test.exs -- `coding-loop/FR-2180/S1` (restart's model differs from the recording).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex (where the `repair` event is recorded; `turn/repair.ex` holds only the prompt) -- the `repair` event recorded without its `round` field.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_requests_test.exs -- `coding-loop/FR-2180/S3` (fields differ).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` green.
- [x] 3.2 {tier: deep} {tokens: 60000} Move `merge`, `conflict`, `plan_split` and `review` into modules under `packages/lagrange_loop/lib/lagrange/loop/turn/`, with `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex` becoming the `review` kind and keeping its public `review/3` as a delegate. Also move the `gate` runner turn of `coding-loop/FR-2158`, as kind `gate` with entry `:runner`. Extend `coding-loop/FR-2180/S1` to these kinds.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/review.ex -- the review declared with the coder's tools.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_requests_test.exs -- `coding-loop/FR-2180/S1` (review tools differ from the recording).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` green.
- [x] 3.3 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2180/S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_names_no_kind_test.exs`: a source scan of `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `packages/lagrange_loop/lib/lagrange/loop/runner/*.ex` for registered kind names in `case`, `if`, `cond`, function heads and `==`. Then remove what it finds.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a helper `defp fault_kind(:review, st)` whose head names the `review` kind.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_names_no_kind_test.exs -- `coding-loop/FR-2180/S2` (`runner.ex:977 names the turn kind review`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner_names_no_kind_test.exs` green.

## 4. The ladder (`coding-loop/FR-2181`)

- [x] 4.1 {tier: standard} {tokens: 40000} Write `coding-loop/FR-2181/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/ladder_test.exs`. Then add `Lagrange.Loop.Turn.Ladder` (`next/3` from the event log's count per task and tier), add `ladder:` with its defaults and the cycle and missing-tier checks to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and remove the model comparison in the moved `repair` and the marker stripping in `escalate`. Update `packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs` and `packages/lagrange_loop/test/lagrange/loop/mechanical_tier_test.exs` where they assert on the removed internals.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/ladder.ex -- escalation decided by comparing the session's model with the next entry's.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ladder_test.exs -- `coding-loop/FR-2181/S2` (no escalation when both tiers run on sonnet).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/ladder.ex -- the count kept in the process only.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ladder_test.exs -- `coding-loop/FR-2181/S1` (no escalation after the restart).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/ladder_test.exs test/lagrange/loop/tier_route_test.exs test/lagrange/loop/mechanical_tier_test.exs` green.
- [x] 4.2 {no-behavior: docs text} {tier: mechanical} {tokens: 8000} Document `Lagrange.Loop.Turn`, `turn_kinds:` and `ladder:` in `packages/lagrange_loop/usage-rules/` and `docs/agents/codemap.md`.

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate declare-each-turn-kind-once --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
