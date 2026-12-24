## 1. Pin and spare (`deployment/FR-1576`)

- [ ] 1.1 Write `deployment/FR-1576/S1` to `S3` first in `packages/lagrange_host/test/pinned_test_images_test.exs` over a fake docker CLI on the path; all are red on the base, which has no pin step. Then add the role step and the reclaim's check of the pin file. Fault-injection plan: tag without checking the digest (caught by S1 with a wrong-digest fixture); pull when the digest is present (caught by S1); reclaim ignores the file (caught by S3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/pinned_test_images_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-each-products-pinned-test-images-on-the-check-host --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
