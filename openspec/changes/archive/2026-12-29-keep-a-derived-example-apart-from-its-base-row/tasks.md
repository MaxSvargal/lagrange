## 1. Seeding

- [x] 1.1 Write verification/FR-1403/S1 and S2 first in `packages/lagrange_resource/test/lagrange/examples/derived_identity_test.exs`: S1, a resource with an eager identity on `title` passes its base and its `missing_row` and `from_<state>` examples run in one test; S2, a derived example whose change sets the identity attribute keeps the value it sets. S1 red on the base (`{:invalid, :title}`). Then make identity attributes unique per derived example (design D1). Fault-injection plan: make only the base unique; S1's example collides. Second: make every identity unique, the changed one too; S2's value is replaced. {tokens: 30000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/derived_identity_test.exs` green; S1 red on the base.
  Decision: the input of a derived example takes unique identity values too, not only its `given` rows, because the base's own update leaves its input value in its row and the example's input collided with that row (S1 stayed red with unique `given` rows alone).
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex -- derived values left as drawn (no `apart`); S1 and the two unique-value tests went red.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex -- the identity the change sets made unique too; S2 went red.
  Caught-by: packages/lagrange_resource/test/lagrange/examples/derived_identity_test.exs -- (the base and its missing_row example pass in one test; a row the base names by identity is unique; an input identity the base names is unique; a derived change keeps the identity value it sets).

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate keep-a-derived-example-apart-from-its-base-row --strict`. {no-behavior: gate runs}
  Verify: each passes.
