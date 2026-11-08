## Context

`Gatehouse.Tests.Closure` keys a test file by the files its closure holds; a file declaring `@moduletag closure: :tree` holds every source. The two guards walk `packages/*/lib/**` and `packages/*/test/**` with `Path.wildcard`, which the closure parse cannot see, so their key never moved and a recorded pass would have hidden a break. Precommit steps run on `paths:` scope and run no test (`docs/agents/testing-runs.md`).

## Decisions

### D1. The tag is the selector

`Ops.Gates.Runs.tree_guards/0` takes the graph (`Affected.graph/2`), keeps the tests under `ops/test/` whose source matches the settings' `tree` regex, drops those `Closure.unpassed_in/3` finds passed, and runs the rest as `mix test <files>` in `ops` with `GATEHOUSE_TEST_PASSES` set to `Affected.selection/3`'s run file, as `Ops.Lanes.due_tier/4` does. No second list of guards exists.

### D2. Scope by paths

The step's `paths:` are `packages/*/{lib,test,test_kit,dev}/**`, `ops/lib/**`, `ops/test/**` and `ops/layers.exs`, `.gatehouse.exs`: the sources of the tree key. A diff outside them skips the step; a diff inside runs it only when the key has no pass.

### D3. Recorded passes are shared with prepush

The run file records the pass in the store `affected` reads, so prepush skips the guards the commit already proved.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `mix gatehouse.affected --gate` in precommit | Rejected: selects the whole suite by closure, minutes not seconds. |
| `Ops.Lanes.due_tier/4` | Pattern reused (unpassed files, run file, ops lane env); tiers differ, so not called. |
| `Closure` `closure: :tree` | Reused unchanged. |

## Enforcement

`testing/FR-1119` is tested in `ops/test/gates/tree_guards_test.exs`. `docs/agents/testing-runs.md` carries a `(check: ...)` pointer.

## Risks / Trade-offs

- [Any source edit reruns the guards once] -> about 22 s, once per changed tree, only in a diff under the paths.
