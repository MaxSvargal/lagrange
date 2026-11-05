# SCR-001: model-access/FR-070/S3 names an app that cannot run its test

Recommended: accept: `model-access/FR-070/S3` names `lagrange_model_access` as its app, where the test can run.

Status: decided
Decision: accepted as proposed (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: model-access/FR-070/S3 (proposed/contract.yaml)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - id: model-access/FR-070/S3
>   test: test/lagrange/engine/flow/unpriced_spend_test.exs
>   app: lagrange_engine

## Why the loop cannot satisfy it

The scenario says the estimated price of a call to the unpriced adapter
model reaches the run's budget. That price is computed by the `:api` loop
in `lagrange_model_access`. `lagrange_engine` does not depend on
`lagrange_model_access`, so a test in the engine's suite cannot run that
loop. A fake harness in the engine would supply the very figure under
test, and the test would pass with the pricing removed.

## Fault layer

Contract

The test path is right; only the app is wrong. The test exists at that
path in `lagrange_model_access` and drives `Budget.open_call/2`, the
`:api` loop and `Budget.settle/4` the way the model role does (design
D5).

## Proposed replacement

> - id: model-access/FR-070/S3
>   test: test/lagrange/engine/flow/unpriced_spend_test.exs
>   app: lagrange_model_access

## Behavior change?

**NO**

The scenario's observable behavior is unchanged: the same calls, the
same budget, the same parked second call. Only the suite that runs the
test changes.

## Blast radius

contained
Capabilities affected: model-access

## Downstream regeneration required

- [x] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for <criterion ids>

## Alternatives considered

Add `lagrange_model_access` as a test dependency of `lagrange_engine`.
Rejected: it inverts the package layering (model access sits on the
engine), and the boundary gate refuses the cycle.

Keep the test in the engine with a stub harness that reports 24 USD.
Rejected: the stub supplies the estimate, so removing the estimate in
`Catalog.price/2` would not fail the test.

## Decision

Decided 2026-11-05: accepted as proposed (owner, 2026-11-05). Applied to
`proposed/contract.yaml`: `model-access/FR-070/S3` names
`app: lagrange_model_access` at the same test path, and design D5 says
so. The test already lives there (task 2.2).
