## Why

A gate host starts and throws away PostgreSQL servers all day. The shared
`lagrange-test-pg` stops itself after 30 minutes with no client
(`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:35`), and its
data is on tmpfs, so each restart rebuilds every template by running the
migrations again. A run that needs a server of its own (a `machine_global`
lane, `LAGRANGE_TEST_FRESH_SERVER=1`) starts one, migrates a template into
it and removes it at the end (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:577`,
`:999`). Each own server holds up to 1.5 GB of tmpfs outside `heavy.slice`.

## Evidence

- Host 217, 2026-11-23: 178 container starts by the loop account, 20 of
  them own test servers, and 7 restarts of the shared server, each followed
  by a template rebuild.
- An Axonn prepush starts about two own servers for its `machine_global`
  lanes, and one more for each alone rerun of a `machine_global` test.
- `docker system df` showed about 18 GB of reclaimable images and build
  cache; the prune itself is `keep-a-hosts-workspace-under-a-ceiling`.

## What Changes

- **A gate host keeps the shared server up (`testing/FR-1498`).** The idle
  stop takes its minutes from `LAGRANGE_TEST_PG_IDLE_MINUTES`; `0` turns it
  off. The `loop_host` role sets `0` for loop accounts, so templates survive
  between runs.
- **Own servers are reused, not removed (`testing/FR-1498`).** A run that
  ends with a server of its own drops its run databases and hands the server
  back to a pool of the account, keeping its templates. The next run that
  needs its own server takes a free pooled server of the same size before it
  starts a new one. A pooled server unused for 30 minutes is removed, and the
  pool holds at most `lagrange_loop_heavy_runs` times the `machine_global`
  lanes of a run.

## Non-Goals

- No change to which tests need their own server.
- No image or build-cache prune here: `keep-a-hosts-workspace-under-a-ceiling`.
- No change on a developer machine: the idle stop stays 30 minutes there.

## Capabilities

### New Capabilities

- `testing/FR-1498`: test database servers stay warm on a gate host.

### Modified Capabilities

None.

## Impact

`packages/lagrange_test_kit` (`LagrangeTestKit.Database`) and the
`loop_host` role's account environment.

## Metric

Own test server starts per day on host 217: 20 on 2026-11-23; target at most
the pool size. Shared server restarts per day: 7; target 0.
