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

- `Gatehouse.StaleDependents` marks for a clean rebuild each built Hex
  dependency compiled against another lock entry of a dependency below it,
  at any depth, by removing its `compile.elixir_scm`, the marker
  `mix deps.get` removes for the dependents of what it fetches. Mix then
  rebuilds it in order, partitioned or not. Each build it finds current
  gets a stamp of the lock entries below it beside Mix's manifest, so a
  copied or seeded build carries it; a build without a stamp is judged by
  its app file being no older than those below it.
- `Gatehouse.Gates.main/3` runs it over the checkout's builds and its
  `packages/*` builds before any step, and `Ops.Lanes.prepare/2` again
  after seeding package builds.
- `Ops.Starter` (`ops/lib/starter.ex:21`) drops its own
  `MIX_OS_DEPS_COMPILE_PARTITION_COUNT=1`.

## Non-Goals

- Fixing Mix. The upstream report the operator approved names this gap.
- Partition counts and the budget of `testing/FR-908`.

## Decisions

- 2026-11-24, operator in chat: approved as recommended.
- 2026-11-24, operator in chat: fix the bugs another way, change the
  approach, apply best practice. The cause found since: Mix rebuilds a
  dependency whose own lock entry moved and keeps the builds of its
  dependents (`Mix.Dep.Loader` `validate_manifest/1`); only
  `Mix.Dep.Fetcher` marks dependents, and only for what it fetches into
  the current build path. A lock moved by git, a package build beside the
  root's, and a seeded build keep code compiled against the old version:
  spark 2.7.10 with ash built on 2.7.9 gives `@_spark_dsl_opts` undefined
  and the `:repo` DslError; the revert to 2.7.9 gave the `Spark.Dsl`
  reds above. A full `mix deps.compile` does not heal it: it rewrites
  every manifest and rebuilds no dependent. Partitions were not the cause:
  about 30 partitioned runs did not reproduce a race. What Changes now
  marks dependents in place of compiling outdated dependencies serially,
  and the overload classification item is dropped: with the cause gone,
  no such red is left to classify.
