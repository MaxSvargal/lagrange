## 1. A green verdict passes with no VM (target: 0 Mix boots for a recorded green tree)

- [ ] 1.1 Test first: `testing/FR-1610/S1` in `packages/gatehouse/test/gatehouse/githooks_commit_gate_verdict_test.exs` (the fixtures of `githooks_commit_gate_record_test.exs`, a stub `mix` that appends to a file), red on the base, which starts `mix gatehouse.run`. Then read the record first in `pre-commit` (design D1). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a hook that reads the record only after the VM fails S1. {tier: standard}
  Fault-injection: `packages/gatehouse/priv/githooks/pre-commit` -- the early read is removed; S1 finds a `mix` call.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_verdict_test.exs` (`testing/FR-1610/S1`).
  Fault-injection: `packages/gatehouse/priv/githooks/pre-commit` -- the early read accepts a red row; `githooks_commit_gate_record_test.exs` finds a red tree committed.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_record_test.exs`.

## 2. The hook's gate takes the route (target: 0 hook gates on the loop host while a seat is answered)

- [ ] 2.1 Test first: `testing/FR-1609/S1` and `S2` in `packages/gatehouse/test/gatehouse/githooks_commit_gate_route_test.exs` with a stub route and a stub seat, red on the base, which runs the gate in the checkout. Then route the hook's gate through `CommitGate` (design D2, D3). Verify as in 1.1. Oracle: a gate that runs locally with a seat answered fails S1. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/commit_gate.ex` -- the route is skipped; S1 finds a step run in the checkout.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_route_test.exs` (`testing/FR-1609/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/commit_gate.ex` -- `GATEHOUSE_LOCAL_ONLY` is ignored; S2 finds the seat asked.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_route_test.exs` (`testing/FR-1609/S2`).
- [x] 2.2 Hotfix (lane slotacct-1202, RESHER loop tasks parked on 2026-12-01 as "the gate failed and named no step, a harness fault": the hook's gate ran on a seat through `lagrange-mix`, the green verdict stayed in the seat's clone and the hook exited 75). Test first: `testing/FR-1609/S3` in `packages/lagrange_host/test/loop_host_mix_test.exs` with a seat `mix` that records a row, red on the base. Then `lagrange-mix-seat` writes the rows the command added to `OUT_DIR/verdicts.jsonl` and `lagrange-mix` appends them to the record of the checkout. Verify `cd packages/lagrange_host && mix test test/loop_host_mix_test.exs` green (13 tests). {tokens: 20000}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix-seat` -- send the whole seat record (`tail -n +1`) instead of the rows the command added; the seat's older red row arrives.
  Caught-by: `packages/lagrange_host/test/loop_host_mix_test.exs` (`testing/FR-1609/S3`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate route-the-commit-hooks-gate-and-read-its-verdict-without-mix --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
