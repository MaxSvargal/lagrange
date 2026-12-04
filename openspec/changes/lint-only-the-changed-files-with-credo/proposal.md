## Why

RESHER runs `credo --strict` over its whole tree, 1,408 files, in every
precommit (`resher@3affbe59fe25:mix.exs:226`). From 2026-11-17 to midday
2026-11-23 the gate logs on dev1 hold 645 credo analyses, 56,816 s in all,
median 76 s and p90 143 s, about 2.4 hours a day, for changes that touch a
handful of files. Its rules then say tooling is Lagrange's and nothing new
goes into its `tools/` (`resher@3affbe59fe25:CLAUDE.md:30`), so it cannot
narrow credo itself.

Gatehouse already narrows the formatter to the changed files: the preset's
planner gives `format` the changed `.ex`, `.exs` and `.heex` files that
still exist (`packages/gatehouse/lib/gatehouse/planner/diff.ex:35-42`), and
the step passes them on
(`packages/gatehouse/lib/gatehouse/steps.ex:51-61`). There is no `credo`
step (`packages/gatehouse/lib/gatehouse/steps.ex:2-10`). RESHER's approved
change 212 moves its precommit onto the preset's steps, so a planned
`credo` step is what lets it drop the whole-tree run.

## What Changes

- **`testing/FR-1539`: a `credo` step the preset's planner narrows.** A
  gate that names `:credo` gets a step that runs `mix credo --strict` on the
  paths the planner gives it. `Gatehouse.Planner.Diff` gives it the changed
  `.ex` and `.exs` files that still exist outside `deps/` and `_build/`,
  runs it whole when `.credo.exs` changed, and skips it when neither
  applies. Under `Gatehouse.Planner.Whole`, and so in a prepush, it runs
  whole. No preset adds it; a product names it in its `gates:`.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| The preset plans steps from the diff | `testing/FR-1134` |
| A step on unchanged inputs is cached | `testing/FR-1132` |

## Non-Goals

- Making credo a Lagrange dependency or adding it to `:product`. Lagrange
  does not run credo; the step runs the product's own `credo` task.
- Credo's own `diff` command, which analyses two trees and is slower than a
  whole run.

## Who uses it

RESHER first: `resher@3affbe59fe25:mix.exs:226` runs `credo --strict` in
its precommit today, and RESHER draft `225-check-only-changed-files-with-credo`
(branch `draft/sweeps-1123` of `resher.git`) names `:credo` in its gates.
A product that leaves `:credo` out of `gates:` keeps its own alias.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: FR-1539 is added.

## Impact

- `packages/gatehouse/lib/gatehouse/steps.ex`,
  `packages/gatehouse/lib/gatehouse/planner/diff.ex`.
- `packages/gatehouse/test/gatehouse/planner/diff_test.exs`,
  `packages/gatehouse/test/gatehouse/steps_test.exs`.
- No resource or migration changes.

## Metric

- RESHER precommit credo time on dev1: baseline median 76 s over 1,408
  files, about 2.4 h a day; target the files of the diff, a few seconds
  plus credo's load time (about 4 s).
