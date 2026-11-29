## 1. The kit's object store on the surface (target: a suite that starts ExUnit itself reaches the kit Garage with no host variables)

- [x] 1.1 Test first: `testing/FR-1581/S2` and `S3` in `packages/lagrange_test_kit/test/lagrange_test_kit/objects_env_test.exs` against `KitTest.BucketStub` (moved from `test/lagrange_test_kit/bucket_test.exs` to `test/support/bucket_stub.ex`), and `testing/FR-1581/S1` in `packages/lagrange_test_kit/test/examples/objects_env_test.exs` against the kit's store through `KitTest.S3` (`test/support/kit_s3.ex`). Then add `objects_env/1`, `objects/1` and the private `own_bucket/2` to `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` by design D1 to D3, move `use_bucket/2` onto `own_bucket/2`, add the `@surface` row, the README row and section, the `hermetic` line of `packages/lagrange_gen/usage-rules.md`, the usage rule, the CHANGELOG line and the `api.snapshot` line. Oracle: on the base S1 to S3 find no `LagrangeTestKit.objects_env/1`. Verify: 178 `lagrange-lane-gate lagrange precommit-step:affected` runs the three files green, with `test/lagrange_test_kit/bucket_test.exs` still green.
  Fault-injection: `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` -- `objects/1` keeps the config's bucket in place of the run bucket `own_bucket/2` returns; `testing/FR-1581/S2` sees `shared-test-bucket`.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/objects_env_test.exs` (`testing/FR-1581/S2`).
  Fault-injection: `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` -- `own_bucket/2` returns the remover on `{:fallback, _}` too; `testing/FR-1581/S3` sees a remover.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/objects_env_test.exs` (`testing/FR-1581/S3`).
  Fault-injection: `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` -- `objects/1` keeps only the five connection keys and drops the store's other `LAGRANGE_OBJECTS_*` variables; `testing/FR-1581/S2` misses `LAGRANGE_OBJECTS_ADMIN_ENDPOINT`.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/objects_env_test.exs` (`testing/FR-1581/S2`).
  Fault-injection: `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` -- `objects/1` returns the variables built before `own_bucket/2`; the bucket of `testing/FR-1581/S1` is the development bucket, not one named for the run.
  Caught-by: `packages/lagrange_test_kit/test/examples/objects_env_test.exs` (`testing/FR-1581/S1`).
  Verified 2026-11-29 by lane tkfinish-1129: the code and tests landed on main in 5af74627f; on 178 `lagrange-lane-gate lagrange step:affected` over a throwaway commit touching the four files (never landed) ran `test/examples/objects_env_test.exs`, `test/lagrange_test_kit/objects_env_test.exs`, `test/lagrange_test_kit/bucket_test.exs` and `test/lagrange_test_kit/garage_sse_c_test.exs`: `lagrange_test_kit: Result: 9 passed`, `affected: passed`, exit 0.

## 2. SSE-C evidence for the encryption draft

- [x] 2.1 Keep the 178 probe of the kit Garage's SSE-C handling as `packages/lagrange_test_kit/test/lagrange_test_kit/garage_sse_c_test.exs`, asserting what design.md `## Evidence` item 3 records, so a Garage pin that changes the answer fails a test. Verify: 178 `precommit-step:affected` runs it green. {no-behavior: a characterization test of the pinned Garage image}
  Verified 2026-11-29 by lane tkfinish-1129: the test landed on main in 128781a46; the same 178 `step:affected` run ran `test/lagrange_test_kit/garage_sse_c_test.exs` (3 tests) green inside `lagrange_test_kit: Result: 9 passed`.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate give-a-product-the-kit-object-store --strict`, 178 `precommit` and 178 `precommit-step:affected`. Verify that each exits 0. {no-behavior: gate runs}
