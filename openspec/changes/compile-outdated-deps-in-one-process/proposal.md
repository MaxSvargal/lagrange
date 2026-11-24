## Why

`testing/FR-908` gives every child VM of a gate
`MIX_OS_DEPS_COMPILE_PARTITION_COUNT` from the budget
(`packages/gatehouse/lib/gatehouse/budget.ex:152`). Mix 1.20.4's
partitioned `deps.compile` breaks when a lock change leaves a built
dependency outdated: one partition removes and rebuilds it, and the
other partition clients keep the dependency state they loaded at start.
A dependent sent to such a client fails with the rebuilt dependency's
modules missing, and the failure kills the rebuild, so every later run
of that build meets the same stale dependency.

MEASURED 2026-11-24 on the gate host: after a spark 2.7.10 attempt was
reverted to 2.7.9, four prepush runs in a row went red on it:
`packages compile alone`, four `boundary.packages` builds, the starter
product and the pre-lane compile of `affected`
(`Spark.Dsl`, `Spark.Dsl.Fragment`, `Spark.Dsl.expand_modules/3`
undefined in lagrange_engine, lagrange_resource and lagrange_billing).
Declaring spark in lagrange_resource fixed its ordering but not
lagrange_billing's. One run with `MIX_OS_DEPS_COMPILE_PARTITION_COUNT=1`
in the host's user manager healed every build. Gate overload
classification called one of these reds an overload and reran it.

## Evidence

- `~/.claude/orchestrator/decisions.tsv` rows lagrange-1124k through
  lagrange-1124n: the four red runs and the healing serial run.
- Lagrange commits 91cea16ee (spark declared in lagrange_resource) and
  2d04bd101 (the starter's serial compile).

## What Changes

- Before a partitioned compile, the gate runners check the build for
  dependencies whose lock or app file is out of date and compile those,
  and only those, in one process first; the partitioned compile then
  finds every dependency built.
- `Ops.Starter` (`ops/lib/starter.ex:21`) drops its own `MIX_OS_DEPS_COMPILE_PARTITION_COUNT=1`
  and uses the shared rule.
- A dependency compile failure naming a module of another dependency is
  a cause of its own in the overload classification
  (`packages/gatehouse/lib/gatehouse/environment.ex:33`), not an overload.

## Non-Goals

- Fixing Mix. An upstream report is the operator's call.
- Partition counts and the budget of `testing/FR-908`.

## Decisions

- 2026-11-24, operator in chat: approved as recommended.
