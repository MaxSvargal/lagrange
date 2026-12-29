## Why

The test kit starts its database only as a container
(`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:950`). On a machine
whose Docker is off, a suite that names no server stops, and every test that asks
the kit for its own server fails. MEASURED 2026-12-30 on the owner's Mac
with Docker off and PostgreSQL 18 installed: 15 of the test kit's 312 tests
and one kernel test failed for this reason alone. A person can name a server
in `DATABASE_URL`, but the tests that need the kit's own server refuse one.

Four more test kit tests need the object store. No Garage binary runs
outside its container here, so they belong to the Docker tier.

## What Changes

- When Docker does not answer and the PostgreSQL major version of the pinned
  image is installed, the kit starts that PostgreSQL itself
  (`testing/FR-12209`). Docker keeps the first place where it answers, so no
  host changes.
- The line a run stops with names the third way out.
- The four object store tests carry the `integration_docker` tag. The kit
  probes that tier, so they still run in a plain `mix test` where Docker
  answers.

## Metric

`failed_tests_without_docker`: the test kit's and the kernel's tests that
fail with Docker off for want of a server the kit starts. 20 on 2026-12-30,
target 0.

## Impact

`packages/lagrange_test_kit` (`Database`, a new internal `NativeServer`),
the starter's README line. No product change.
