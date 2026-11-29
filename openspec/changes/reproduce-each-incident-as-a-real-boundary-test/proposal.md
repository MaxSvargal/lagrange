## Why

The warm seed of loop slots was "fixed" by at least seven changes since 2026-11-15 and still does not work on the loops host (lane lgtestreview-1129, design.md `## Evidence`). Every closing test replaced Mix, the very boundary that breaks, with a stand-in that behaves the way its author believed Mix behaves:

- `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs:13` defines "a mix stand-in" that builds `dep_a` "only when it is not there ... as Mix builds a dependency it finds unbuilt". Real Mix decides by its manifests, the build's absolute paths, the working directory, the lock and file mtimes, and none of that runs in the test.
- The fixture has one dependency at `deps/dep_a`, so an app name always equals a `deps/` directory name. `Warm.fill/4` relies on exactly that: it keeps only the `_build` apps named by a directory of `deps/` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:225`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:250`). RESHER consumes Lagrange as one git dependency, `deps/lagrange`, whose 25 packages are path dependencies under `deps/lagrange/packages/*`. No seed has ever held one of them, and every RESHER slot compiles them itself: 7 apps per slot in slots 2, 3 and 5 on 2026-11-29 between 08:47 and 08:58Z.
- In `packages/lagrange_loop/test`, 85 of 255 test files pass a stand-in for a command (`cmd:`, `run:`, a written fake binary) and 57 write a fake executable. 3 files run real `mix`, and none of them is a warm or slot test. Real git is well covered: about 200 files build real fixture repositories through `LoopCase` or `World`.
- Each fix task named a `Fault-injection:` and a `Caught-by:` test, and each planned fault was caught. Those lines prove that a test notices a change to the code. They cannot show that the code's model of the tool is right, because the test shares that model.

## What Changes

- **An incident fix is caught by a test at the real boundary (`testing/FR-1617`).** A change whose proposal has a `## Incident` section (date, host, symptom, the boundary crossed: `mix`, `git`, `files`, `postgres` or `process`) SHALL have a behaviour task whose `Caught-by:` test file is tagged `real_boundary: BOUNDARY`. That file SHALL NOT replace that boundary: for `mix`, no `cmd:` or `run:` option, and no executable named `mix` written by the test. Its fixture is built from the incident's captured state: the directory layout, the `mix.exs` and `mix.lock` shapes and the absolute-path relation, captured on the host by a listing and never with secrets. Stand-ins are allowed beyond the boundary (network, agent, systemd). `mix openspec.check` reports a tick that breaks this. A `real_boundary` test is never excluded by `mix test.affected` or the lane gate.
- **The warm seed gets a golden layout test with real Mix (`testing/FR-1618`).** A scratch Mix project with the RESHER shape (a root app, a git-like dependency directory `deps/fw` whose `packages/a` and `packages/b` are path dependencies, and one plain dependency `deps/c`) is compiled with real `mix`. It fills a seed, seeds a slot at another absolute path, and runs real `mix compile` there. The slot SHALL compile no dependency app, and the seed's list of kept apps SHALL equal a golden file. On main today it is red: `a` and `b` are left out of the seed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1617` and `testing/FR-1618` (added).

## Non-Goals

- Banning stand-ins. They stay right for what lies beyond the boundary and for unit tests of pure logic. The rule binds incident fixes only.
- Fixing `Warm`: lgslotwarm-1129 does that. `testing/FR-1618` is the oracle its fix must pass. The test file is written by that change's owner, or after it lands.
- Running real Mix on the CPU-saturated loops host: the tests run on 178 like every other test.

## Metric

- Incident fixes since 2026-11-15 whose closing test drove the real broken boundary: 0 of the 6 warm or slot attempts traced (design.md). Target: every change with `## Incident`.
- Probe: `bash packages/lagrange_loop/priv/probes/slot-builds.sh resher` on the loops host, exit 0 when the 3 newest seeded RESHER slots built no dependency app themselves (from `prove-each-fix-on-the-real-host`, design D6).
- Owner: orchestrator.

## Impact

- `packages/gatehouse_openspec`: the tick check in `Gatehouse.OpenSpec.TaskLedger` reads the `Caught-by:` file's tags and stand-in options.
- `packages/gatehouse`: `Gatehouse.Tests.Lanes` keeps `real_boundary` tests in every selection.
- `packages/lagrange_loop`: a new test file `packages/lagrange_loop/test/lagrange/loop/warm_real_mix_test.exs` and its golden file. The app `lagrange_loop` is named in the contract.
- `docs/agents/testing.md`: one row for the `real_boundary` tag.
