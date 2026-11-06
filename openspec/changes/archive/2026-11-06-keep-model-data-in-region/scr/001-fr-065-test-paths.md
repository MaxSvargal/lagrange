# SCR-001: contract.yaml names one test file for model-access/FR-065/S1 and S2, and neither scenario lives there

Status: accepted
Decision: accepted (orchestrator, standing permission 1, 2026-11-06); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: model-access/FR-065/S1, model-access/FR-065/S2
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> ```yaml
>   - id: model-access/FR-065/S1
>     test: test/lagrange/model_access/openai_compatible_test.exs
>     app: lagrange_model_access
>   - id: model-access/FR-065/S2
>     test: test/lagrange/model_access/openai_compatible_test.exs
>     app: lagrange_model_access
> ```

## Why the loop cannot satisfy it

`test/lagrange/model_access/openai_compatible_test.exs` does not exist in
`lagrange_model_access`. S1 is proven in
`test/lagrange/model_access/api/openai_compatible_test.exs` (tagged
`subject: "model-access/FR-065/S1"`) and S2, a tool step that stays off the
adapter, in `test/lagrange/model_access/resident_binding_test.exs`
(tagged `subject: "model-access/FR-065/S2"`). The grader and
`ops/scripts/archive-ready.sh` therefore report both tests as missing.

## Fault layer

Contract

## Proposed replacement

> ```yaml
>   - id: model-access/FR-065/S1
>     test: test/lagrange/model_access/api/openai_compatible_test.exs
>     app: lagrange_model_access
>   - id: model-access/FR-065/S2
>     test: test/lagrange/model_access/resident_binding_test.exs
>     app: lagrange_model_access
> ```

## Behavior change?

**NO**

The same tests prove the same scenarios. Only the two paths in the
contract change to the files that carry them.

## Blast radius

contained
Capabilities affected: model-access

## Downstream regeneration required

- [x] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for model-access/FR-065/S1, model-access/FR-065/S2

## Alternatives considered

Moving both tests into the contract's file: rejected, because each lives
beside the code it exercises (the adapter, the resident binding) and the
tasks' `Caught-by:` lines already name those files.

## Decision

By: orchestrator, standing permission 1
Date: 2026-11-06
Status: accepted

Rationale: The rows for `model-access/FR-065/S1` and `S2` name the files that hold and key the tests. The patch `001-fr-065-test-paths.contract.patch` carries the exact hunk. The same tests prove the same scenarios, so this is contract text only. The orchestrator applies the patch to `contract.yaml`,
which is read-only to the lane.
