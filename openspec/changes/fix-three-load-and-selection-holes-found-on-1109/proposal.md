## Why

Three defects surfaced on 2026-11-09. Each fits the method of an
approved change, but those changes are approved, so their task lists
stay as they are and this draft holds the work.

- `packages/lagrange_host/test/loop_host_prepush_test.exs:567`
  (`deployment/FR-258/S3`) failed once with "Could not find
  play.yml" and passed on retry. The cause is unknown.
- `mix precommit`'s affected selection did not pick `CredentialsTest`,
  which fails under dash on the Mac. The storage package's
  cross-package scan is suspected.
- The `ops` suites time out under load.

## What Changes

- Reproduce the flake with `mix gatehouse.flake --repeat 20 --load 2`
  and fix the cause. No sleep and no wider timeout.
- Reproduce the miss with `mix gatehouse.affected --explain`, fix the
  cross-package scan, and add a test that the selection picks
  `CredentialsTest` for the change that should reach it.
- Find why the `ops` suites time out under load and fix that cause.
  No timeout bump.

## Non-Goals

- Editing the tasks of the related changes below.
- Other flakes; they stay with the related change's list.

## Impact

- `packages/lagrange_host/test/loop_host_prepush_test.exs` and what
  it runs.
- `packages/gatehouse` (`Gatehouse.Tests.Closure` and the storage
  scan) and its tests.
- The `ops` test suites and what they wait on.

## Related

This change exists because
`name-the-load-flakes-and-fix-them-at-their-causes` and
`key-tests-over-the-lock-rows-they-reach` are approved and take no
new tasks. The first owns the flake method and the load timeouts; the
second owns `mix gatehouse.affected`.
