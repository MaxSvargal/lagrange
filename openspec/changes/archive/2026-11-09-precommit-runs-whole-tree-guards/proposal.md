## Why

A lane changed `packages/lagrange_engine` and `packages/lagrange_kernel`, `mix precommit` passed, and the 58-minute server `mix prepush` went red on two whole-tree guards in `ops/test/promoted/` (`package_tests_test.exs` and `package_names_its_dependencies_test.exs`). Both read every package tree at run time, so a package edit can break them, but precommit runs no test and the pass store keys them by their own closure, which holds none of the package files.

## What Changes

- **Whole-tree guards declare `@moduletag closure: :tree`**, so their recorded pass is keyed by every source file and a package edit moves it. The two named guards get the tag.
- **`mix precommit` gains a step, `tree_guards`**, scoped by `paths:` to the package sources and the ops sources. It selects the `ops` test files that declare `closure: :tree` and have no recorded pass under their current key, runs only those, and records the pass. A diff outside those paths, or a tree whose key already holds a pass, runs none.
- **A `closure: :tree` file in `ops/test` is therefore run at commit**; prepush's `affected` step reuses the pass the precommit recorded.

## Non-Goals

- Running the ops suite, or `mix test.affected`, at commit time.
- A list of guards held apart from the files: the tag is the declaration.
- Changing what the guards assert.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1119`.

## Impact

- `ops/lib/gates.ex` (the step), `ops/lib/gates/runs.ex` (its body), two promoted guard tests (the tag), `docs/agents/testing-runs.md` and `docs/agents/gates.md` (one line each).

## Consumers

- `mix precommit`, run by every lane before a commit. Cost: about the two guards' 22 s once per changed tree; zero when nothing under the paths changed or the key holds a pass.
  Escape hatch: none needed; the step is the same check prepush runs.

## Assumptions

- `closure: :tree` is the existing, honest declaration for a test that scans the source tree; its sources include `packages/*/lib`, `packages/*/test` and `ops/lib`, which is what both guards read.
