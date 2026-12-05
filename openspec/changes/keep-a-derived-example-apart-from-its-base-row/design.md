## Context

See proposal.md, Why.

## Evidence

- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex:143`: the base runs before the example in one test.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex:119`: `missing_row` reuses the base's `given`.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex:136`: `seed/3` makes an identity unique only when the attribute is unset.
- Lane derive1-1125, `constraint_refusals_test.exs`, the sound `Doc` with `identity(:unique_title, [:title], eager_check?: true)`: `Doc.update/missing_row: expected outcome :not_found, got {:invalid, :title}`.

## Decisions

### D1. Unique identity values per derived example

`Derive.values/2` marks each identity attribute of a `given` row `:unique` unless the derived change sets that attribute. The derived example's own input gets a fresh value for each identity attribute it does not set, too: with given rows alone the input still collided with the base row and S1 stayed red (lane kit-1201a, 2026-12-01). Rejected: running the example without its base, because `verification/FR-059` makes a passing base the example's precondition.
