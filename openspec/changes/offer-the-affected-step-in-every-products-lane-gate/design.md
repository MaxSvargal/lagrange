## Context

`lagrange-lane-gate` validates the gate word in one `case` (`lagrange-lane-gate:126-130`) and builds the run line in a second
(`:1096-1100`). The step name is passed through to `mix gatehouse.step`, which refuses a name the product does not declare. The
RESHER refusal text of 2026-11-27 lists its declared steps, so the information exists on the seat; the usage line does not
carry it.

## Decisions

- **D1. A fallback, not a RESHER special case.** `affected` is a selection, not a product step; every product that sets
  `gates: [preset:]` already has `gatehouse.affected`. The gate maps the name when the product declares none.
- **D2. A declared step wins**, so Lagrange's own `affected` step (with contract graders) is unchanged.
- **D3. Say the names where the agent looks.** The refusal and the usage line carry them; no new verb.

## Evidence

- Lane brief of gapdrafts-1127 (2026-11-27), item A: RESHER answer "no step affected; the steps are readonly, test_integrity, precommit, dead_paths, prepush".
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:94`, `:126-130`, `:1099`.
- `~/lanes/rs11h-1127.md:40-46`: whole-suite precommit runs of RESHER, the reason a brief asks for the affected step alone.

## Risks / Trade-offs

- [A product whose affected run needs setup its precommit alias does] -> the fallback runs after the same `prepare` line as every gate; a product that needs more declares the step.
