## 1. No admission lock (`coding-loop/FR-403`, `coding-loop/FR-402` removed)

- [x] 1.1 Remove the lock admission: `Lagrange.Loop.Locks` keeps only the contract's `shape:` marks; the watch's start rule, `Claims.check/3`, `Claims.wait/1`, `Claims.refusal/1`, the claim's `locks` field and the `apart` line rule go; `loop: [shared_paths:, exclusive_paths:]` load and are read by nothing. {tokens: 60000} {tier: deep}
  Verify: `lagrange-lane-run lagrange files:...locks_test.exs,claim_check_test.exs,priority_test.exs,claims_test.exs,claims_race_test.exs,line_affinity_test.exs,...` green; `batch_property_test.exs` green locally.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/claims.ex` -- `taken/4` refuses a change while any other change holds a live claim.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/claim_check_test.exs` -- `coding-loop/FR-403/S1` and `S2`, red (1/3 passed on 178, 2026-12-29).

## 2. No run holds its slot on an ask (`coding-loop/FR-364`)

- [x] 2.1 A base merge conflicting only on ignored paths drops them and merges in the run; a harness fault parks its task and the run goes on. {tokens: 40000} {tier: deep}
  Verify: `ask_moves_on_test.exs` on a seat green.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- the base merge skips `unignored/2`, so a conflict on ignored build output stays a conflict.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/ask_moves_on_test.exs` -- `coding-loop/FR-364/S5`, red (1 of 2 passed on 178, 2026-12-29).

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} `mix compile --warnings-as-errors` in `packages/lagrange_loop`, `mix openspec.check`, `openspec validate start-every-change-and-leave-asks-to-the-end --strict`. {tokens: 10000} {tier: standard}
