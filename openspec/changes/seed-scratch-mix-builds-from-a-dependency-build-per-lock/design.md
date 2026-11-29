## Context

`ScratchProduct` builds a product that depends on `lagrange_resource` by
path, once in `test` and once in `prod`, to prove where the test kit lands
(`testing/FR-928`, `testing/FR-1337`). The build output must be its own,
because the assertion reads the package's ebin in that build path. The hex
dependencies' builds need not be its own: they are the same bytes for the
same lock, versions and environment.

## Evidence

All MEASURED 2026-11-23, read only, on 130.17.17.61.

- dev1 duration store `/home/dev1/loops/lagrange/.git/lagrange-test-durations`
  (5,559 files, decoded with `binary_to_term`): 10,398 tests, 23,452 s.
  The 30 slowest hold 6,934 s (30%). First:
  `test_kit_reaches_the_test_build_test.exs` 990,471 ms, second
  `test_kit_build_test.exs` 879,638 ms. 79 tests run over 30 s, 912 over
  5 s.
- One profiled compile (`MIX_ENV=test mix compile --profile time`, nice 19,
  at load 66 to 70), in a worktree of `origin/main` seeded with the loop's
  newest warm seed `/home/dev1/loops/_loop/warm/d3aed885.../`, which holds
  `deps` and the 126 dependency builds: it compiled the 28 repo apps, 2,261
  files, in 226 s wall and 604 s CPU (522 user, 82 system), with a peak RSS
  of 0.95 GB. No hex dependency was compiled.
- A cold build of the same tree on a lane-gate seat
  (`/home/dev1/loops/_loop/gates/efca5434-precommit-4cfcf7d.log`) compiled
  12,926 files under 267 `==>` headers. So hex dependencies are about 82% of
  the files of a cold build. ESTIMATED: a scratch build seeded with them
  keeps about a fifth of its compile, so 990 s falls to 200 to 300 s.

## Goals / Non-Goals

**Goals:** the scratch build compiles only the path package and the
scratch app.

**Non-Goals:** sharing the scratch app's own build between tests.

## Decisions

### D1. Seed from the checkout in `test`, from a keyed cache otherwise (`testing/FR-1491`)

For `test`, `ScratchProduct.build/2` calls `Ops.Lanes.seed_builds/2`'s
copy rule (hex dependencies only, the optional-dependency guard included)
into `<tmp>/_build/test/lib` before `mix compile`. For `prod`, the key is a
sha256 of `mix.lock`, the Elixir and OTP versions and the env. The first
test that misses compiles the dependencies once into
`<git-common-dir>/lagrange-scratch-deps/<key>/` under a `:global` lock,
writes `COMPLETE` last, and later tests hard-link from it, as
`Lagrange.Loop.Warm.seed_slot/4` does. Rejected: `Fixtures.once/2` (it
lives for one VM, and the two tests run in separate VMs).

### D2. Cold is opt-in (`testing/FR-1492`)

`build(tmp, env, cold: "reason")` keeps today's empty build path for a test
whose point is a cold build.

## Risks / Trade-offs

- [A stale seeded build hides a dependency compile error] → the key holds
  the lock and versions; a changed lock is a new key and a cold fill.
- [Two runs fill one key at once] → the `:global` lock and the `COMPLETE`
  marker; a half fill is removed and redone.

## Forward review

### Related changes

`cut-the-cost-of-the-slowest-tests` (approved; other slow tests),
`split-the-last-long-pole-test-files` and `start-the-long-poles-first`
(drafts; scheduling), `start-loop-worktrees-from-a-warm-build`
(approved; the same seeding for loop worktrees).

### Options

Two-way door: test support only; removing the seed restores cold builds.

### Load and time budget

MEASURED baseline 990 s and 880 s per selecting run. Seeding copies about
110 MB of dependency builds (hard links for the keyed cache).

### Complexity

O(dependencies) file links per build.

### Resource bounds

At most two keys are kept, about 120 MB each; the oldest is removed when a
third is filled.

### Recursion and re-entry

None.

### Failure and degraded mode

A failed seed logs one line and builds cold, as today.

### Security and tenancy

n/a: build artefacts of the checkout's own lock.

### Public interface

`ScratchProduct.build/3` gains `cold:`.

### Observability

The two files' durations in the store; a fill prints `scratch deps: filled KEY`.

### Second and third step

The same helper can serve the gated fixture projects of the gatehouse
suite once they depend on hex packages.
