## 1. The claims of a tick

- [ ] 1.1 Write `coding-loop/FR-12473/S1`, `S2` and `coding-loop/FR-344/S5` first in `packages/lagrange_loop/test/lagrange/loop/claims_batch_test.exs`, then read the claims by one `git cat-file --batch` in `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex` and refresh the watch's own from half an hour on in `packages/lagrange_loop/lib/lagrange/loop/claims.ex`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/claims_batch_test.exs test/lagrange/loop/claims_lapse_test.exs` is green.
