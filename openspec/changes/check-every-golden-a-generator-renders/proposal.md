## Why

On 2026-11-30 the hotfix check of `derivemerge-1130` went red twice on
goldens a generator renders, and the orchestrator re-recorded and
re-formatted them by hand three times.

- `da94942b58` (2026-11-25) changed `lagrange_gen`'s lib, two templates and
  nine `lagrange_gen` goldens, but not the five `lagrange_ai` and
  `lagrange_payments` goldens the same generator code renders: they were
  last recorded on 2026-11-05 and were stale on that commit's own tree.
  `741a87bd08` then added one line to each of the five; its message says
  they had turned the derivemerge hotfix check red on 178.
- `cc660f5159` (a merge into derivemerge, 2026-11-30) wrote
  `packages/lagrange_gen/priv/templates/subscriptions/domain.ex` as
  `resource(...)` with parens; `1c9d1d7079`'s message reports
  `packages/lagrange_gen/test/lagrange_gen/templates_test.exs:137` red on
  178 and claims to restore the template, but the commit holds only
  `gatehouse_install_project_test.exs`, and the template at its tip still
  has parens (4 matches).

Three gaps let this happen, each MEASURED 2026-12-01 in this worktree:

- **A template change selects no test.** After touching
  `packages/lagrange_gen/priv/templates/subscriptions/domain.ex`,
  `mix gatehouse.affected --since HEAD --dry-run` printed "0 of 2180 test
  files selected"; after touching
  `packages/lagrange_gen/lib/lagrange_gen/resources.ex` it printed 2180 of
  2180. The `tests: sources:` globs of `./.gatehouse.exs:42-47` hold no
  `priv/templates` file, and a template is read by a path relative to
  `priv/templates`, which no literal rule resolves
  (`packages/lagrange_gen/lib/lagrange_gen/template.ex:16`,
  `[:code.priv_dir(app), "templates", path]`; the caller writes
  `template("subscriptions/domain.ex")`,
  `packages/lagrange_gen/lib/lagrange_gen/subscriptions.ex:38`).
- **Recording is one golden at a time.** `GOLDEN_RECORD=1` makes
  `Gatehouse.Tests.Golden.check/3` write the file of the test it runs in
  (`packages/gatehouse/lib/gatehouse/tests/golden.ex:15`), so the author
  must know which packages render through the changed code; nothing tells
  them, and nothing refuses a golden edited with no generator change.
- **A template formats two ways.**
  `mix format --check-formatted packages/lagrange_gen/priv/templates/subscriptions/domain.ex`
  wants `resource(...)` with parens, while the whole-project
  `mix format --check-formatted` passes (9 s). The commit hook formats the
  named files (`packages/gatehouse/priv/githooks/pre-commit:86`,
  `mix format --no-compile $clean`), and the diff planner narrows `format`
  to the changed paths (`packages/gatehouse/lib/gatehouse/planner/diff.ex:35`),
  so a commit or a gate rewrites the template the golden expects without
  parens. The templates' rules come only through `import_deps`
  (`packages/lagrange_gen/priv/templates/.formatter.exs`, since `43a4bb0f6f`).

## What Changes

- **A template change selects the tests that reach its reader
  (`testing/FR-1639`).** It extends the approved `testing/FR-1434`: a
  changed file under a package's template root also selects every test
  whose closure holds a source of that package with a literal naming the
  file relative to the root. A change to `subscriptions/domain.ex` then
  selects the `lagrange_payments` and `lagrange_ai` golden tests that reach
  `LagrangeGen.Subscriptions`, not only the tests of `lagrange_gen`.
- **Re-record every golden a diff selects, and only those
  (`testing/FR-1640`).** `mix gatehouse.golden.record [--since REF]`
  records, across packages, the golden tests the diff selects, when the
  diff changed a template or a generator source; otherwise it refuses
  naming each golden. The same rule is a check: a branch that changes a
  `.golden` file whose test the branch diff does not select fails it.
- **A template formats the same named or whole (`verification/FR-9108`).**
  The templates' `.formatter.exs` lists the DSL locals it keeps without
  parens explicitly, and a guard test formats each template named alone and
  as part of the project and fails naming each template whose two results
  differ.

## Overlap with other changes

- `select-tests-for-data-files-and-alarm-a-red-proof` (approved, not yet
  implemented, `testing/FR-1434`): a changed priv file selects the tests
  whose literal or `# guards:` header names it, else every test of its
  package. Once it lands, a template change selects the `lagrange_gen`
  tests, `templates_test.exs` among them, but no test of another package:
  the payments and ai goldens name no template, they reach it through a
  `lagrange_gen` source whose literal is relative to `priv/templates`.
  `testing/FR-1639` adds that reader cause on the same selection code and
  keeps its rule that a priv file is not a source.
- `select-tests-by-what-they-cover` (approved, `testing/FR-1381` to
  `FR-1384`): selects by a coverage map, which a template is not in; its
  design leaves non-code files to static selection, which is what
  `testing/FR-1639` extends. No shared code beyond `Gatehouse.Tests.Closure`.
- `format-a-touched-file-without-compiling-the-umbrella` (draft,
  `verification/FR-1583`): where a format of one file runs and what it may
  compile; `verification/FR-9108` is what that format produces for a
  template. Both touch the commit hook's `mix format --no-compile`; neither
  changes the other's rule.
- `refuse-a-commit-the-hook-cannot-format` (approved): the hook refuses a
  file it cannot format; here the hook can format it and gets a different
  answer.
- `platform/FR-098` (living spec): goldens hold a generator's output; this
  change keeps them current, it does not change what they hold.
- `keep-the-generator-off-templates-it-did-not-write`,
  `derive-every-generated-module-name-in-one-place` (approved): rely on the
  goldens; no shared code.

## Non-Goals

- Changing the golden file format or `Gatehouse.Tests.Golden.check/3`.
- Selecting by templates of another package: a source that reads another
  package's templates keeps a `# guards:` line naming them, which
  `Gatehouse.Tests.Closure` already follows
  (`packages/gatehouse/lib/gatehouse/tests/closure.ex:963-987`).
- Formatting rules of code outside `priv/templates`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1639` and `testing/FR-1640`.
- `verification`: adds `verification/FR-9108`.

## Impact

- `gatehouse`: the priv selection of `Gatehouse.Tests.Closure` (from
  `testing/FR-1434`) and `Gatehouse.Tests.Settings` (a `template_roots:`
  key), a new `mix gatehouse.golden.record`, a check for golden edits.
- `.gatehouse.exs`: `tests: template_roots: ["priv/templates"]`.
- `lagrange_gen`: `priv/templates/.formatter.exs` gains
  `locals_without_parens`; a guard test.
- Products on the `lagrange` schema get the same selection and task.

## Metric

Hand re-records and re-formats of goldens or templates after a red check:
3 on 2026-11-30 (`741a87bd08`, `cc660f5159`, `1c9d1d7079`). Target 0: a
commit that changes a `.golden` file without the task's output line counts
as one.
