## Context

The kit gives a run its own object store bucket only through `LagrangeTestKit.start/1` with `objects: {app, key}`
(`testing/FR-086`). That route ends in the private `use_bucket/2`
(`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:518`), which asks `LagrangeTestKit.ObjectStore.env/1`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/object_store.ex:27`) for the store, fills the connection with
`LagrangeTestKit.Bucket.connection/2` (`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:44`), makes the run
bucket with `Bucket.provision/2` (`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:26`) and writes it into
one app's `Application` env. A suite that starts ExUnit itself (RESHER's `test/test_helper.exs`) and code that reads
the OS variables (RESHER's `s3_test.exs`) cannot use it, and both modules are internal
(`packages/lagrange_test_kit/lib/lagrange_test_kit/object_store.ex:11`,
`packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:10`).

## Goals / Non-Goals

Goals: one public function that returns the store's variables with a run bucket and cleans the bucket up; the same
store finding as `objects:`, so a 178 seat needs no host variables. Non-Goals: see proposal.md.

## Decisions

### D1. The name is `objects_env/1`, on `LagrangeTestKit`

The kit has no written function-naming rule (`docs/agents/conventions.md`, "Naming", covers change ids and
capabilities only), so the name follows the kit's own vocabulary. `objects` is the word the kit already uses for the
store: the `objects:` option of `start/1` and the `LAGRANGE_OBJECTS_*` variables. `env` says what comes back: OS-style
variables, as `Env.with_env/1` and `ObjectStore.env/1` use the word. It sits on `LagrangeTestKit` beside `start/1`,
the entry it stands in for, so the internal modules stay internal.
Rejected: `LagrangeTestKit.ObjectStore.env/1` made public (it starts no bucket and returns the caller's whole env);
`Bucket.provision/2` made public (it needs a connection the caller cannot build without `ObjectStore`).

### D2. The caller passes its environment, and the function returns a map

`objects_env(env)` takes the environment (`System.get_env()` in a suite) and returns only the `LAGRANGE_OBJECTS_*`
variables: those the store's environment holds (the container's admin endpoint and token too) and the five connection
keys from `Bucket.connection/2`, with `LAGRANGE_OBJECTS_BUCKET` the run bucket. It writes no OS or `Application` env:
the product decides where they go (`setup_all` context, or its own config read). Taking `env` keeps the kit's own
`System.get_env/0` calls where they are (`surface.baseline` counts them, and they only shrink).

### D3. One bucket step for both routes; removal after the suite

The private `own_bucket/2` provisions the bucket and returns the connection with the bucket and a remover, or the
connection as it is and no remover after printing the same one-line warning `use_bucket/2` printed. `objects_env/1`
registers the remover with `ExUnit.after_suite/1` through `after_last_run/1`, so a `--repeat-until-failure` run keeps
its bucket until the last repeat, as the run database does. The `@doc false` `objects/1` returns the pair, so a test
can call the remover without ending its suite.

### D4. The integration test runs in the plain lane

`test/examples/objects_env_test.exs` carries no tier tag. The kit's `:integration_docker` tests never run in a gate:
`ops/tiers.exs` gives that tier lanes only in `packages/lagrange_host`, `packages/lagrange_browser` and `ops`, under
`mix test.tiers`, and `lagrange_test_kit`'s helper names no tiers. The plain lane on a 178 seat reaches the kit's store
(the development store or the container, Evidence 2), which is the host this requirement is for.

## Risks

- On a machine with neither the development store nor Docker, `test/examples/objects_env_test.exs` fails at its put,
  naming the refused endpoint. That is a machine without the store FR-1581 promises; the stubbed scenarios still run.
- Base finding, not fixed here: `test/lagrange_test_kit/object_store_test.exs` ("the container serves a run its own
  bucket") and `test/lagrange_test_kit/kit_containers_test.exs` are `:integration_docker` and run in no gate (D4).

## Evidence

1. rsgarage-1127 (RESHER, 2026-11-27, `~/lanes/rsgarage-1127.md` on dev1): gate1 on lane be44c9aaf, storage lane
   "0 tests, 30 invalid, 47 excluded", setup_all "not set: LAGRANGE_OBJECTS_ENDPOINT, ..."; probe3 with internal
   calls: "Result: 28/30 passed", only the two SSE-S3 tests failing.
2. Same report, probe3: the internal `ObjectStore.env/1` plus `Bucket.provision/2` reached the kit Garage from a 178
   seat with no `LAGRANGE_OBJECTS_*` set.
3. SSE-C probe on 178 (this lane, 2026-11-27 15:20Z). It ran from scratch tree f7450d8dd on base d2521f9ee, which was
   never pushed. The probe failed on purpose so that its line would print, because a passing lane's output stays in
   178's `/tmp`.
   - Store: the kit's `lagrange-test-garage` container, image `dxflrs/garage:v2.4.1@sha256:9c96caa2...`.
   - Key: 32 bytes made in the test, never printed.
   - Put with SSE-C: 200, with the algorithm and the key MD5 echoed.
   - GET: 200 with the key (same bytes), 400 without a key, 400 with another key.
   - HEAD: 200 with the key (algorithm header, length 8222), 400 without a key, 400 with another key.
   - Copy with the source key and a new key: 200. The copy reads with the new key (same bytes) and gives 400 with
     the old key or with none. A copy without the source key: 400.
   - SSE-S3 put: 200, and HEAD answers without `x-amz-server-side-encryption`.
   - The bytes on disk could not be read: the container keeps `/var/lib/garage` on tmpfs, which `docker cp` does not
     see.
   - `test/lagrange_test_kit/garage_sse_c_test.exs` keeps these answers as assertions (task 2.1).
