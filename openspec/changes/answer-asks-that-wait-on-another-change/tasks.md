## 1. The rule and its resume (`coding-loop/FR-1879`, `coding-loop/FR-1880`)

- [x] 1.1 Write `coding-loop/FR-1879/S1` to `S3` and `coding-loop/FR-1880/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs`, after `let-the-steward-answer-the-common-asks` has landed; red on that base, which has no `waits_on_change` rule. Then the rule in `steward/ask_rules.ex`, the hold state and the resume step in `steward.ex` and the digest rows (design D1 to D5).
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/steward_waits_on_change_test.exs --max-cases 2`, on 178 through `precommit`.
  Decision: the hold lives in the steward state under `waits` keyed by run; a held run is skipped by its entry and resumed by a per-pass step that answers the latest ask of the run; `hold_days` (default 7) is an entry limit. A landing is an archive on main or a `landed` event of the ask's loop store.
  Decision (orchestrator, Q1 (a)): a resume the host refuses as `already decided by` drops the hold as `coding-loop/FR-1882` does for an action, with a `dropped` digest row and no try, instead of answering again every pass; scenario `coding-loop/FR-1879/S4`.
  Not run here: the lane runs in operator mode; the tests are written and wait for the 178 precommit (task 2.1).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex -- the rule holds a change that is already archived
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs -- "an ask that cannot be held is skipped"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the resume step never clears the hold, so every pass answers again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs -- "a wait on an open change is held and then resumed"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the stale check is dropped
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs -- "a hold that never ends escalates once"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the digest row of a resume is not written
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs -- "the digest names every step"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the resume keeps the hold on an already decided refusal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs -- "a resume another decider answered first drops the hold"
- [ ] 1.2 After the lane lands, the orchestrator adds the policy row for `waits_on_change` and records the first `promoted` digest entry. {no-behavior: host inventory and one observed promotion}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Run on lane `lane/mac-answer-asks-that-wait-on-1205` at base 3a49c1c5a2 (Mac, 2026-12-05): `mix gatehouse.openspec.ids` 0 collisions, `mix openspec.check` exit 0, `openspec validate --strict` valid, `steward_waits_on_change_test.exs` and `steward_ask_rules_test.exs` 11 passed. Open: the precommit gate; this lane does not use 178, so it runs in the landing's prepush on 217.
