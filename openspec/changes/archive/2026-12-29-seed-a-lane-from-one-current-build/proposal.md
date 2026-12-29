## Why

On 178 on 2026-12-15 six `mix gatehouse.lane.new` runs started at once sat for 25 minutes and more, printing "Waiting for lock on the build directory (held by process N)". The lock was not the fault. Those lines come from the outer runs at startup, waiting a few seconds on the source checkout's `_build/dev`, and each nested run held only its own lane's lock. The real cost is the seed. `~/loops/resher/_build/test` holds 152 apps but only 12 `compile.elixir_scm` manifests: `Gatehouse.StaleDependents` removed the rest on 12-11, and nothing built that env again, because the loops build in `_build/as-USER`. So every warm lane copied a stale build (`packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:249`; see `## Evidence`), and its session hook (`mix gatehouse.githooks`) compiled every dependency again: all 160 `ebin` directories of lane sdui-1215 were rewritten after 10:12.

The same copy took `_build/as-dev1bel` (551 MB) and `_build/as-dev2bel` (625 MB), owned by the gate account. The coder `dev2bel` builds in its own `as-dev2bel`, which the seed had filled with gate's files and the right `mix.lock` seed, so every mix call failed on `File.touch!` of `lagrange_boundary.app` with "not owner" (lane rs190b-1215).

## Evidence

- `~/loops/resher/logs/events.jsonl` `lane_setup` rows on 178: warm lanes have `hook_s` of 1400 to 3400 s and `copy_s` of 200 to 1400 s; on a Mac with a current build the hook takes about 30 s.
- `find ~/loops/resher/_build/test/lib -name compile.elixir_scm | wc -l` is 12 against 152 apps; `as-dev2bel/test` is the same (12).
- `~/manual/lanes-1214/rs190b-1215.report`: "could not touch ... `_build/as-dev2bel/dev/lib/lagrange_boundary/ebin/lagrange_boundary.app`: not owner".

## What Changes

- **One current build for all lanes (`testing/FR-9177`).** Before a warm lane copies a sibling's build and rebases its manifests (`testing/FR-9176`, change reuse-the-cloned-build-in-a-new-lane), `Gatehouse.OpenSpec.Warm` runs `mix deps.loadpaths` with `MIX_ENV=test` in the sibling when an app of its test build has no `compile.elixir_scm`. Mix's build lock lets one run compile while the others wait, and those find nothing left to do. The run is bounded by `Gatehouse.Child`'s hang bound. When it fails or hangs, the lane is seeded as before, and a note names the process Mix reported holding the lock.
- **No account's build root in a lane (`testing/FR-9178`).** `LaneNew.clone_in/2` leaves out `_build/as-*`, at the top and in each package. That also cuts about 1.2 GB from each copy on 178.
- **A coder's root of foreign files is copied again (`deployment/FR-9345`).** The agent CLI's `as_user` script copies `_build/as-USER/ENV` again when a path in it belongs to another account, even when its seed matches `mix.lock`. A path still foreign after that is named on stderr.

## Non-Goals

- Changing the running lanes or their worktrees, or anything on 178 by hand. The first `lane.new` after landing brings `~/loops/resher/_build/test` current.
- The FR-1507 shell clone in `session-start.sh` and the loop's `launch.sh` seeding of `as-ACCOUNT`: they are left as they are and named in the hand-back.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-9177`, `testing/FR-9178` added.
- `deployment`: `deployment/FR-9345` added.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Warm` (`warm/2`, new `outdated/1`), `Gatehouse.OpenSpec.LaneNew` (`clone_in/2`).
- `lagrange_loop`: `Lagrange.Loop.Agent.Cli` (the `as_user` script).
