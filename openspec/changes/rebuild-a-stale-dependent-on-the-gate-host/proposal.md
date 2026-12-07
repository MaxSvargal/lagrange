## Why

The gate host keeps one warm `_build` per checkout, and on 2026-11-23 it
held a build that no longer matched its sources. Lagrange train round 1123u
on host 217 failed `tree_guards` with a type warning about a struct field
that the tree's `lagrange_ops` path dependency had already changed. The
same tree compiled clean on the Mac. Removing
`ops/_build/test/lib/lagrange_ops` on the host and running again cleared it
(design.md, `## Evidence`). A red that a person repairs by deleting a
directory costs a 25-minute round and tells the coder nothing true about
the code.

## What Changes

- Before a gate run, the host compares each path dependency's sources
  with what its build of the dependent app was made from, and removes a
  build that is older, so Mix rebuilds it (`testing/FR-1836`).
- A red that a clean build turns green is recorded as an environment
  fault, never as the change's red.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`
  (the clone's prepare step)
- `packages/gatehouse` if the check lives in `mix gatehouse.heavy`
