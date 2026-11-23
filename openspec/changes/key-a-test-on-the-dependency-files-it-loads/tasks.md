## 1. Keys

- [ ] 1.1 Write testing/FR-1501/S1 and S2 first in
  `packages/gatehouse/test/gatehouse/tests/dependency_key_test.exs`, then
  replace the root lock in the keys with the dependency file hashes and Hex
  entries, and map templates to their module `{tokens: 60000}`

## 2. Templates and gates

- [ ] 2.1 Drop `mix.lock` from the `globals:` of the three templates; run
  `mix precommit` and `mix openspec.check` `{tokens: 15000}`
