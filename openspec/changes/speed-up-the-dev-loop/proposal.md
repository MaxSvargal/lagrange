## Why

The landing of `0ade5fcc` took about 92 minutes. It selected 1020 of 1020 test files, and the Docker host tier ran alone for about 57 of those minutes. Most of that work had passed on an earlier landing with the same inputs, and the gate reran it because a pass was never recorded or a recorded pass was never trusted.

- The prepush suite step selects by the pass store, not by a diff (`ops/lib/gates.ex:82`, `affected.ex:235`). Every key holds `mix.lock` (`closure.ex:167`). The `mix.lock` bump in `931fcb4a` landed through a path that ran no suite step, so no key of the next tree had a pass and the next landing ran all 1020 files.
- Four test helpers never attach the recorder: `packages/lagrange_host`, `ops`, `packages/gatehouse` and `packages/gatehouse_openspec`. Their 178 files and the `integration_docker` tier lanes of `lagrange_host` and `ops` are due on every landing whatever changed.
- A tier lane's key misses the role and scenario directories its container tests mount, because a closure follows a string path only to a regular file. So recording those passes today would let a role edit skip the Molecule run.

## What Changes

The items are ordered by the time they save on a landing whose inputs did not change.

- **Every suite records its passes** (about 3400 s on each landing where the host tier's inputs did not change). The four helpers attach the recorder. A lane that runs green and records no file fails, naming its helper.
- **A tier lane declares its inputs** (the soundness side of the item above). Each gate tier entry in `ops/tiers.exs` lists the files outside the Elixir closure that its tests read, and those files join the key of each tagged file. A role edit makes the host tier due, and a docs edit does not. A gate tier with no `inputs:` fails the gate.
- **The full-run triggers are stated.** The globals stay as they are, and the lane table, the tier registry and the `tests:` settings of `.gatehouse.exs` join them. The modules an app's `test_helper.exs` references, the test kit among them, join the closure of every test in that app.
- **The template build reuses the package's compiled dependencies** (the first template build, given as about 400 s). Once `_build/template` exists, its hex dependency builds are cloned from `_build/test` when both were compiled from the same `mix.lock`.
- **The lane budget is measured, then decided.** A task measures the heavy-run turns at units 1 and 2 under the prepush load and records a decision. No requirement changes unless the measurement shows a saving.

Cut, because no saving could be shown:

- A per-partition result cache. The per-file pass store is that cache, and a relanding after a failure already selected 191 files, not 1020.
- A Spotlight check in `mix lagrange.doctor`. That task runs the release's boot checks (`lagrange.doctor.ex:5`), and no doctor in the repository checks the workstation.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: which suites record their passes, what a tier lane's key covers, which files reselect every test, and how the template build compiles.

## Impact

- `ops/tiers.exs` (an `inputs:` key) and `ops/lib/lanes.ex` (`due_tier/3` keys over it).
- `Gatehouse.Tests.Closure` (inputs and helper references in a key), `Gatehouse.Tests.Lanes` (a green lane that recorded nothing), and `.gatehouse.exs` `tests: [globals:]`.
- The test helpers of `lagrange_host`, `ops`, `gatehouse` and `gatehouse_openspec`.
- `Lagrange.Platform.Release.Template` or `LagrangeTestKit.Database.mix_build/3`, after `lane/template-race` lands.

## Non-Goals

- GitHub CI, Hex publishing, or skipping any prepush step. The gate stays complete, and every saving comes from not redoing work whose inputs did not change.
- Narrowing a `mix.lock` change to the dependencies it moved. A lock change still reruns every test.
- Per-scenario Molecule inputs. A tier lane keys per tagged file here; `spend-fewer-heavy-runs` maps role files to scenarios, and the two meet in a follow-up.
- Why the `931fcb4a` landing ran no suite step. The landing script lives outside this repository.

## Assumptions

- "ops gates" in the request means the code that decides which test runs where and with what environment: `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex`, `ops/tiers.exs` and the `tests:` settings of `.gatehouse.exs`. `ops/lib/gates.ex` lists steps and does not change a test's outcome, so it is not a trigger.
- Gatehouse's own selection code is not a trigger. A change to how a closure is computed changes the keys it touches, and those files are selected again.
- `lane/template-race` (`7148b927`) lands before the template group starts. On `main` the template compiles into `_build/test` and pays no separate build.

## Consumers

- Reelsberry: `apps/reelsberry/test/test_helper.exs` calls `LagrangeTestKit.start`, so the helper-reference rule and the stated triggers decide which of its files rerun.
- Axonn: the same rule through its pin, and the green-but-unrecorded lane failure for any helper of its own that skips the kit.

Cost: one `inputs:` key per gate tier, one closure rule for helper references, one lane failure, and a dependency clone in the template build.
Escape hatch: `mix test.lanes --full` and `mix test.affected --since REF` select without the store, and a tier entry may list `inputs: :all` to make its lane due on every run.
