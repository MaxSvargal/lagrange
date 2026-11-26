## Context

`Mix.Dep.Fetcher` removes `.mix/compile.elixir_scm` of each fetched package and its parents under the build path of the
project that runs it. `Mix.Tasks.Deps.Loadpaths` compiles only the packages whose status asks for it. A package directory
with its own `_build` never ran the fetch, so a parent there keeps its old compile.

## Decisions

### D1. What is stale

A Hex package of a build is stale when a package its `mix.lock` row lists has a built version that differs from the lock, or
a scm stamp newer than its own, or is itself stale. The second part finds a build left half raised by an earlier red run.
It reads the lock's rows, the built `.app` versions and the stamps' mtimes; it keeps no record of its own.

Rejected: a stored hash of the lock per build. It cannot tell that a build was already half raised when the record began.
Rejected: deleting the package `_build` on each lock move. It compiles every Hex package again for one moved row.

### D2. Where it runs

Before every compile of a package directory with its own build: in `compile_lane_dir` before its `mix compile`, in
`compile_alone`, in `compile_package` of `boundary.packages` before its `mix compile`, and in `stale_catalogue` of `gettext`
before its `mix do gettext.extract` (`ops/lib/gates/runs.ex:275`), which compiles the directory in `MIX_ENV=test`. Each calls
the one stale set of c5ed6776e; none keeps a check of its own. Path dependencies are left to Mix, which checks them.

Rejected: dropping a package's built Hex dependency in `Ops.Lanes.seed_builds/2` when its manifest `lock:` differs from the
lock. It is a second stale set, and it misses a build left half raised by an earlier red run, which D1 finds by stamps.

### D3. The directory's own compile

When D1 removed a stamp, the directory compiles with `--force` that one time. Evidence 5 shows why: a rebuilt package alone
left the directory's 26 stored warnings in place.

## Evidence

1. Gate host, seat 4, read on 2026-11-25: under `packages/lagrange_admin_kit/_build/test/lib`, spark has 2.7.10 of 03:58 and
   ash 3.38.1 of 03:59, while `ash_backpex` is of 2026-11-21 12:10. The root `_build/test` has `ash_backpex` of 03:21.
   Seats 1 to 3 and 5 to 7 hold spark 2.7.9 there (seat 8 was not listed), so the same move meets each of them.
2. 130, the branch's tree over a copy of a warm 2.7.9 package build, `mix deps.get` at the root, `mix compile
   --warnings-as-errors` in the package: exit 1, 26 warnings, `ash_backpex` not rebuilt.
3. The same lock, the stamp of `ash_backpex` removed, the package compiled with `--force`: exit 0, 0 warnings.
4. The stale `ash_backpex` restored, the package compiled with `--force`: exit 1, 26 warnings.
5. The stamp removed and no `--force`: exit 1, `ash_backpex` rebuilt, the package's stored 26 warnings printed again.
6. `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1957` and `ops/lib/gates/runs.ex:373`: the two package compiles; `ops/lib/gates/runs.ex:109` is the boundary one.
7. Search of `openspec/changes` on main 61469e52a for package builds, dependents and lock moves, and `gatehouse.openspec.related`:
   `admit-trains-and-lane-worktrees-by-their-lock` and `fetch-dependencies-when-the-lock-moves` fetch at the root;
   `seed-each-lane-gate-seat-from-a-warm-build-of-main` fills the root `_build/test`;
   `rerun-a-red-outside-the-diff-on-a-clean-build` is the loop runner's. None marks a package's own build.
8. `land/train14-1124` at c5ed6776e: `Gatehouse.Tests.DepBuilds.mark_stale/2` marks such packages in the lanes' compile,
   `SuiteChecks.compile!`, `boundary.packages` and `packages compile alone`. It passes no `--force`, so a build left with stored
   warnings (evidence 5) is not covered by it. Its branch was found after this draft was written; it names no requirement.
9. 130, a prototype of D1 to D3 over a warm `packages/gatehouse/_build/test`: it marked ash, ecto, igniter, reactor, req and
   spark; after one `mix compile --force` (6.5 min at load 85) it marked none. Over copies of 25 warm package builds it marked
   packages in 22: the first gate of a seat pays those compiles once.
10. Gate host, seat 2 (`/home/gate/lane-gate/lagrange-2`, head fcb0355c2), read only on 2026-11-26: in
    `packages/{lagrange_billing,lagrange_hosting,lagrange_web_kit}/_build/test/lib/lagrange_kernel` the `.app` of 01:31 lists
    495 modules while 182 beams are left, a recompile that deleted the stale beams and failed (seats 1 and 3: 495 and 497).
    In billing's build `spark` and `reactor` were rebuilt at 06:42, `ash` is of 01:31 and `ash_postgres` of 2026-11-25 18:45.
    The `lock:` field of ash's `.mix/compile.elixir` against the seat's `mix.lock`: compiled against reactor 1.0.7 and spark
    2.7.9, the lock names 1.0.8 and 2.7.10; ash_postgres, spark and reactor match. The kernel's `fragments:
    [Lagrange.Resource.PlatformRepo]` resources then fail in their `postgres` section: `required :repo option not found`.
11. 130, the orchestrator's `~/orch/prepush-train31-1125.log` lines 2411 to 2426 of train31 (2026-11-25): `packages/lagrange_hosting: a fresh extract
    differs`, then `Unchecked dependencies for environment test`, with spark, reactor and ash each "the dependency build is
    outdated", the same red in the `gettext` step.
12. gettextfix-1126 (130, the orchestrator's report `~/orch/gettextfix-1126.md`, 2026-11-26): `mix gatehouse.step gettext` on main
    5ec71e01c green locally and on seat 1 of the gate host (`gettext: 4 catalogues fresh`); a race with `boundary.packages`
    ruled out (Mix's build lock serialised both, exit 0); an incremental kernel rebuild ruled out. c5ed6776e is not on main,
    applies there cleanly (merge-tree tree 0faa80bb1), and leaves `stale_catalogue` unmarked.
