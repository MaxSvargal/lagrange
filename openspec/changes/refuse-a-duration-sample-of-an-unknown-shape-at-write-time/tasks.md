## 1. The writer (`testing/FR-1580`)

- [ ] 1.1 Write `testing/FR-1580/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/store_writer_shapes_test.exs` (`async: true`, a temporary store); S1 and S3 are red on the base, which keeps an unknown sample bare. Then add the shape table shared with the reader and the skip count. Fault-injection plan: accept floats (caught by S1); accept a zero factor (caught by S3); refuse the `:at_load` envelope (caught by S2). {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/store_writer_shapes_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate refuse-a-duration-sample-of-an-unknown-shape-at-write-time --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
