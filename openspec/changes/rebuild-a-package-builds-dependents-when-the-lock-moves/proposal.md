## Why

train28-1124 went red on 2026-11-25 in its `affected` step, with no test run: the compile of `packages/lagrange_admin_kit`
stopped on 26 `undefined module attribute @_spark_dsl_opts` warnings. The branch moved spark 2.7.9 to 2.7.10 in `mix.lock`,
and spark 2.7.10 renames the attribute that the `__using__` macro of each downstream DSL sets. The root build rebuilt every
package that depends on spark and was clean. The package's own `_build` kept `ash_backpex` as 2.7.9 compiled it.

Mix marks the dependents of a fetched package stale only in the build of the project that ran `mix deps.get`. A lane-gate
seat runs it at the root (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:734`) after a clean
that keeps every `_build` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:723`). The package
directories then compile on their own (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1957`, `ops/lib/gates/runs.ex:373`),
where Mix rebuilds only the packages whose own version moved. So each lock move of a package whose macros changed can turn a
correct branch red on every warm seat, and the step's rerun repeats it.

The same mechanism turned the `gettext` step red on main on 2026-11-26 (design.md, `## Evidence` 10 to 12). Its extract
compiles each package directory in its own `_build/test` (`ops/lib/gates/runs.ex:262`, the `mix` call at
`ops/lib/gates/runs.ex:275`), and `boundary.packages` compiles them too (`ops/lib/gates/runs.ex:107`). On seat 2 of the gate
host `ash` stayed built on spark 2.7.9 and reactor 1.0.7 beside their 2.7.10 and 1.0.8 builds, so the kernel compiled under
billing, hosting and web_kit failed, and the step reported "a fresh extract differs".

The marking itself is written on `land/train14-1124` (commit c5ed6776e, unlanded), with no requirement; this change gives it one
and adds the compile of the directory with `--force` (design.md, `## Evidence` 5 and 8).

## What Changes

- **`testing/FR-1547`: a package build rebuilds the dependents of a moved dependency.** Before a lane directory compiles,
  before a package compiles alone, before `boundary.packages` compiles a package and before the `gettext` step extracts one,
  the gate finds the Hex packages in that build whose dependencies were rebuilt or will be, and removes their scm stamp,
  as `mix deps.get` does in its own project's build. Mix then rebuilds them.
- A directory with such packages compiles itself whole once, so a stored warning of the stale build is not printed again.

## Consumers

- Each Lagrange lane-gate seat: a lock move lands without a red that no line of the branch causes.

Cost: one read of the lock and one stat per built package and directory. A build whose lock did not move removes nothing.
Escape hatch: none needed; a removed stamp costs one compile of that package.

## Non-Goals

- Sharing package builds between seats or seeding them: `seed-each-lane-gate-seat-from-a-warm-build-of-main`.
- The root build, which `mix deps.get` already marks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1547`.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex` (`compile_lane_dir`), the marking of c5ed6776e, and
  `ops/lib/gates/runs.ex`: `compile_alone`, `compile_package` of `boundary.packages` and `stale_catalogue` of `gettext`, every
  compile of a package directory with its own build. Package `gatehouse` and the `ops` project.
