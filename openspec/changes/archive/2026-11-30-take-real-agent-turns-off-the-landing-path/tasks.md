## 1. Remove the real turn from the landing path (`coding-loop/FR-1972`)

- [x] 1.1 Delete the `loop.rehearsal` step and `ops/lib/loop_rehearsal.ex` with their tests; write `coding-loop/FR-1972/S1` in `ops/test/gates/no_agent_turn_test.exs`.
  Verify: `cd ops && mix test test/gates/no_agent_turn_test.exs test/step_key_base_test.exs` green.
  Fault-injection: ops/lib/gates.ex -- put the `loop.rehearsal` step back in the precommit list
  Caught-by: ops/test/gates/no_agent_turn_test.exs:8 -- "the precommit and prepush lists hold no rehearsal step"
- [x] 1.2 Take the rehearsal out of `mix lagrange.land` and the batch land; write `coding-loop/FR-1972/S2` in `ops/test/land_test.exs`.
  Verify: `cd ops && mix test test/land_test.exs test/land_batch_test.exs` green.
  Fault-injection: ops/lib/land.ex -- call `mix lagrange.loop rehearse --stale` before the gates
  Caught-by: ops/test/land_test.exs:280 -- "stale and missing rehearsal records start no turn and land as they are"
- [x] 1.3 Take the rehearsal out of the finish and the host prepush derive; write `coding-loop/FR-1972/S3` in `packages/lagrange_host/test/loop_host_prepush_derive_test.exs`; empty trainq's rehearsal set and delete its rehearsal code.
  Verify: `cd packages/lagrange_host && mix test test/loop_host_prepush_derive_test.exs test/loop_host_trainq_test.exs` and `cd packages/lagrange_loop && mix test test/lagrange/loop/pinned_inputs_test.exs test/lagrange/loop/rehearsal_pending_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- run `mix lagrange.loop rehearse --stale` in derive()
  Caught-by: packages/lagrange_host/test/loop_host_prepush_derive_test.exs:147 -- "the derive starts no agent turn, and the dropped rows travel with the pass"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors` and `mix openspec.check`. Verify each exits 0.
