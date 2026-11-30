## 1. A green verdict passes with no VM (target: 0 Mix boots for a recorded green tree)

- [ ] 1.1 Test first: `testing/FR-1610/S1` in `packages/gatehouse/test/gatehouse/githooks_commit_gate_verdict_test.exs` (the fixtures of `githooks_commit_gate_record_test.exs`, a stub `mix` that appends to a file), red on the base, which starts `mix gatehouse.run`. Then read the record first in `pre-commit` (design D1). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a hook that reads the record only after the VM fails S1.
  Fault-injection: `packages/gatehouse/priv/githooks/pre-commit` -- the early read is removed; S1 finds a `mix` call.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_verdict_test.exs` (`testing/FR-1610/S1`).
  Fault-injection: `packages/gatehouse/priv/githooks/pre-commit` -- the early read accepts a red row; `githooks_commit_gate_record_test.exs` finds a red tree committed.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_record_test.exs`.

## 2. The hook's gate takes the route (target: 0 hook gates on the loop host while a seat is answered)

- [ ] 2.1 Test first: `testing/FR-1609/S1` and `S2` in `packages/gatehouse/test/gatehouse/githooks_commit_gate_route_test.exs` with a stub route and a stub seat, red on the base, which runs the gate in the checkout. Then route the hook's gate through `CommitGate` (design D2, D3). Verify as in 1.1. Oracle: a gate that runs locally with a seat answered fails S1.
  Fault-injection: `packages/gatehouse/lib/gatehouse/commit_gate.ex` -- the route is skipped; S1 finds a step run in the checkout.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_route_test.exs` (`testing/FR-1609/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/commit_gate.ex` -- `GATEHOUSE_LOCAL_ONLY` is ignored; S2 finds the seat asked.
  Caught-by: `packages/gatehouse/test/gatehouse/githooks_commit_gate_route_test.exs` (`testing/FR-1609/S2`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate route-the-commit-hooks-gate-and-read-its-verdict-without-mix --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs}
