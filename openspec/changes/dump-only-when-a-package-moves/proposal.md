## Why

On 2026-11-14 a converge of the loop host reported the package dump step
as `changed` and wrote a new dump under `pre-change/` on every run, with
no package moving. The host keeps a PostgreSQL build newer than the pin in
`services.env`. `package_dump.yml` (from `keep-the-live-cluster`,
`deployment/FR-373`) decides "a package changes" by comparing the list of
installed versions with the list of pinned versions for any difference.
A newer installed build differs from the pin, so the test is true on every
converge, each one dumps every running cluster whole, and the `dumped`
line makes the task `changed`. An operator reading the recap cannot tell a
real change from this noise, and the rotation of `lagrange_pg_dump_keep`
(3) pushes out the dumps made before a real change.

`deployment/FR-373/S2` ("no package change, no dump") only covers the
installed version equal to the pin, so the test file never saw the case.

## What Changes

- **The dump gate asks whether a package will move, not whether it
  differs.** A package counts as moving when it is not installed or when
  the installed version sorts lower than the pin by
  `dpkg --compare-versions`. A version equal to the pin or higher than it
  does not.
- **A converge on a host that keeps a newer build is `ok` and writes no
  dump.**
- **The pin is a floor.** The install task never downgrades a package
  installed above its pin, and the read-back accepts an installed version
  equal to or higher than the pin (design D3).

## Non-Goals

- Downgrading a newer build to the pin. A downgrade of a running
  PostgreSQL server risks the cluster's data; a person who wants the pin
  exact removes the newer package by hand.
- The dump script, its rotation, and the daily dump (`deployment/FR-374`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: one requirement is added, `deployment/FR-384` (the dump
  runs only when a package moves up).

## Metric

Dumps written by a second converge of an unchanged host that keeps a
newer build: 0 (was one set per converge). Changed tasks in that
converge's recap for the dump step: 0 (was 1).

## Impact

- `packages/lagrange_host/priv/ansible/roles/databases/tasks/package_dump.yml`
  (the `when` of the dump task) and
  `packages/lagrange_host/test/pg_live_cluster_test.exs`.
- Needs the lane branch `keep-the-live-cluster` landed first: both files come from it, and it is not on the tree yet, so `depends_on` stays empty.
