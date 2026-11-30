## 1. Seeding

- [ ] 1.1 Write verification/FR-1403/S1 and S2 first in `packages/lagrange_resource/test/lagrange/examples/derived_identity_test.exs`: S1, a resource with an eager identity on `title` passes its base and its `missing_row` and `from_<state>` examples run in one test; S2, a derived example whose change sets the identity attribute keeps the value it sets. S1 red on the base (`{:invalid, :title}`). Then make identity attributes unique per derived example (design D1). Fault-injection plan: make only the base unique; S1's example collides. Second: make every identity unique, the changed one too; S2's value is replaced. {tokens: 30000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/derived_identity_test.exs` green; S1 red on the base.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate keep-a-derived-example-apart-from-its-base-row --strict`. {no-behavior: gate runs}
  Verify: each passes.
