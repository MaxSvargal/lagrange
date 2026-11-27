## Context

The clone on the gate host is reused across runs to keep `compile` warm.
Mix recompiles a dependent when a path dependency's modules change, but the
`ops` project builds `lagrange_ops` into its own `_build`, and that build
was not refreshed when the struct changed in the tree.

## Decisions

- **D1. Find the cause before choosing the fix.** Task 1.1 reproduces it on
  a scratch clone. If Mix misses the change, remove the stale dependency
  build in the prepare step. If the clone's sources were stale instead,
  fix the checkout step.

## Evidence

- 2026-11-23, host 217, `/home/loop/lane-gate/lagrange`: round 1123u failed
  `tree_guards` with a type warning about a changed struct. After
  `rm -rf ops/_build/test/lib/lagrange_ops` the next round passed that step
  with the same tree.
