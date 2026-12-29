## 1. Refuse what the host cannot run

- [x] 1.1 Write `coding-loop/FR-1612/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_act_or_say_why_test.exs` with `Lagrange.Loop.Test.StewardCase` and `Lagrange.Loop.Test.StewardFake` taking `lacks:` from the pass options; S1 is red on the base, which calls `choose` on every pass. Then add the optional callback `lacks/1` to `Lagrange.Loop.Steward.Actions`, `HostActions.lacks/1`, and the refusal of design D1 in `Lagrange.Loop.Steward` (digest entry kind `refused`, a shadow record). Fault-injection plan: refuse the whole policy when one entry lacks a verb; S1 fails on the `split` answer. Second: refuse only in the digest and still match the entry; S1 fails on `choose` being called. Oracle: a steward that never calls `choose` but still writes a start and a failed result row fails S1's decision-row assertion. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_act_or_say_why_test.exs test/lagrange/loop/steward_policy_test.exs test/lagrange/loop/steward_shadow_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- an entry refused for a lacked verb stays in the policy and still takes triggers
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_act_or_say_why_test.exs -- "the host's actions lack the model runner, and a shadow pass lists the refusal"

## 2. Back off

- [x] 2.1 Write `coding-loop/FR-1613/S1` first in the same file with a fixed clock; red on the base, which tries the fourth row. Then add the `failing` state and the backoff of design D2 to `Lagrange.Loop.Steward`. Fault-injection plan: count failures per trigger instead of per entry; S1 tries the fourth row and fails. Second: let the backoff lapse after one pass instead of 15 minutes; the second pass tries a row and fails. Oracle: a steward that stops the entry for good after three failures passes the first two passes and fails the third. {tokens: 25000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_act_or_say_why_test.exs test/lagrange/loop/steward_budget_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/budget.ex -- the backoff of a failing entry ends after one second, not 15 minutes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_act_or_say_why_test.exs -- "three failures with one reason stop the fourth trigger until the backoff ends"

## 3. Name what gets no pass

- [x] 3.1 Write `coding-loop/FR-1614/S1` first in the same file with `repos_setup/2`; red on the base, which says nothing of `gamma`. Then add the report of design D3 to `Lagrange.Loop.Steward.run/1`. Fault-injection plan: count the steward's own rows as a repository's; a `steward` row of a third name adds a digest entry and S1 fails on the count. Oracle: a run that reports every repository of the stream fails on `alpha`. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_act_or_say_why_test.exs test/lagrange/loop/steward_repos_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the report of unnamed repositories counts the steward's own rows
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_act_or_say_why_test.exs -- "rows of a repository the policy does not name are reported once"

## 4. Refuse an unwritable audit first

- [ ] 4.1 Write `coding-loop/FR-1615/S1` first in the same file with the log under a directory of mode `0o555`; red on the base, which calls the verb and then raises. Then add the check of design D4 to `Lagrange.Loop.Steward.run/1` and the exit 1 of the `steward` command in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Fault-injection plan: check only the log's directory when the log exists read-only; a read-only existing log passes the check and S1's sibling case fails. Oracle: a check made inside `Audit.row/5`, after the decision, fails S1 on the start row's verb being called. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_act_or_say_why_test.exs` green.

## 5. Gates

- [ ] 5.1 Run the 178 lane gate, `mix openspec.check` and `openspec validate make-the-steward-act-or-say-why --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
