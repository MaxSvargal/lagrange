## Why

A product whose suite starts ExUnit itself has no public way to reach the kit's object store. RESHER lane
rsgarage-1127 (2026-11-27, report `~/lanes/rsgarage-1127.md` on dev1, findings 1 and 2) moved its storage tests from
MinIO to the kit Garage and went red: "0 tests, 30 invalid", setup_all raising "not set: LAGRANGE_OBJECTS_ENDPOINT,
LAGRANGE_OBJECTS_BUCKET, LAGRANGE_OBJECTS_ACCESS_KEY_ID, LAGRANGE_OBJECTS_SECRET_ACCESS_KEY". Nothing on 178 sets
them, and nothing should: the kit already finds or starts a store.

The pieces exist but are internal. `LagrangeTestKit.ObjectStore` is `@moduledoc tier: :internal`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/object_store.ex:11`); its `env/1`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/object_store.ex:27`) names the store a run uses or starts the
`lagrange-test-garage` container (`packages/lagrange_test_kit/lib/lagrange_test_kit/object_store.ex:68`).
`LagrangeTestKit.Bucket` is internal too (`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:10`); its
`provision/2` (`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:26`), `connection/2`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:44`) and `remove/3`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:60`) make and remove a run's bucket (`testing/FR-086`).
The one public route is `LagrangeTestKit.start/1` with `objects: {app, key}`, which calls the private `use_bucket/2`
(`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:343` and `:518`) and writes the result into the app's
`Application` env. Neither module is in `LagrangeTestKit.surface/0`
(`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:28`), so `package_surface` refuses a product test that calls
them (`testing/FR-055`).

## What Changes

- **`testing/FR-1581`: `LagrangeTestKit.objects_env/1`.** Given the suite's OS environment it returns the
  `LAGRANGE_OBJECTS_*` variables of `ObjectStore.env/1` with every connection key filled and
  `LAGRANGE_OBJECTS_BUCKET` set to a run bucket from `Bucket.provision/2`, and registers the bucket's removal after
  the suite. With no admin API it names the shared bucket and says why once, as `objects:` does. It is a new
  `surface/0` row (practice `hermetic`, example `test/examples/objects_env_test.exs`) and a README row.
- `use_bucket/2` and `objects_env/1` share one private step, `own_bucket/2`; `objects:` behaves as before.
- Test support for the kit's own suite: `KitTest.S3` (signed S3 requests, every header signed) and
  `KitTest.BucketStub` (the bucket test's stub, moved to `test/support` so two test files share it).

## Consumers

- RESHER: `test/resher/files/storage/s3_test.exs` reads the `LAGRANGE_OBJECTS_*` variables; its test helper calls plain `ExUnit.start/1`, so `objects_env/1` is its only kit route (its change 235 task 1.2).
- Any product whose storage adapter reads OS variables rather than its app config: it gets the kit's store and a run bucket without host variables.

Cost: one public function, one surface row, two test support modules.
Escape hatch: a suite that names `LAGRANGE_OBJECTS_ENDPOINT` keeps that store, as `objects:` does.

## Non-Goals

- Making `ObjectStore` or `Bucket` public. One function keeps the surface small and the store logic in one place.
- RESHER's side (its change 235 task 1.2: call `objects_env/1` from its storage tests).
- Encryption at rest. Garage ignores SSE-S3 (rsgarage-1127 finding 2); that is the separate draft
  `encrypt-object-store-data-at-rest`, which uses this change's probe.
- Running the kit's `:integration_docker` tests in a gate (see design.md, Risks).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: adds `testing/FR-1581`.

## Impact

- Package `lagrange_test_kit` (app `lagrange_test_kit`): `lib/lagrange_test_kit.ex` (`objects_env/1`, `objects/1`,
  `own_bucket/2`, one `@surface` row), `README.md`, `usage-rules.md`, `CHANGELOG.md`, `api.snapshot`.
- Tests: `test/examples/objects_env_test.exs` (against the kit's store), `test/lagrange_test_kit/objects_env_test.exs`
  (stubbed), `test/lagrange_test_kit/garage_sse_c_test.exs` (the SSE-C probe kept as a test),
  `test/lagrange_test_kit/bucket_test.exs` (uses the moved stub), `test/support/kit_s3.ex`,
  `test/support/bucket_stub.ex`.
- `packages/lagrange_gen/usage-rules.md`: the `## Tests` line for practice `hermetic`, which `testing/FR-058/S4`
  (`packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/generated_test_forms_test.exs:324`)
  asks of every practice the surface serves.
- No app, resource or module outside the kit.
