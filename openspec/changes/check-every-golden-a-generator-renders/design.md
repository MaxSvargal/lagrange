## Context

See proposal.md - Why. Goldens (`platform/FR-098`) hold one run of a
generator in one file (`Gatehouse.Tests.Golden.check/3`). A generator
reads its templates through `LagrangeGen.Template.read/3` or a package's
own `template/2` helper, by a path relative to `priv/templates`.

## Best practices applied

- **Select by every input, not only code.** A test-impact selector that
  misses a data input (a template, a fixture) gives a green it did not
  earn; Bazel and Pants model such files as declared inputs. FR-1639 adds
  the one reader path the priv selection of `testing/FR-1434` misses.
- **Approval tests are re-approved from a cause, not edited.** A golden
  (approved) file changes because the code that renders it changed; a
  re-record with no such change hides a regression. FR-1640 ties the
  record to the diff and refuses the rest.
- **One formatter configuration, the same result everywhere.** A formatter
  whose output depends on how it is invoked makes hooks and gates fight.
  Explicit `locals_without_parens` does not depend on a dependency being
  loaded or compiled.
- **Reproduce before fixing.** Task 3.1 measures which invocation diverges
  before choosing the rule, and S2 holds the reproduced case.

## Evidence

Read and MEASURED 2026-12-01 in the worktree at `lane/drafts-1201` (base
`c612414313`):

- `mix gatehouse.affected --since HEAD --dry-run` after touching
  `packages/lagrange_gen/priv/templates/subscriptions/domain.ex`: "0 of
  2180 test files selected". After touching
  `packages/lagrange_gen/lib/lagrange_gen/resources.ex`: 2180 of 2180.
- `./.gatehouse.exs:42-47`: `sources:` is
  `packages/*/{lib,test_kit,dev,test}/**/*.ex`, test support and `ops`;
  no `priv`.
- `packages/gatehouse/lib/gatehouse/tests/closure.ex:945-950`: a string
  literal is an edge when it names a file relative to the file's directory
  or the root; `"subscriptions/domain.ex"` is neither.
- `closure.ex:963-987`: a `# guards: PATH` line is an edge to a file or
  directory; no test or source uses it for `priv/templates` today
  (`grep -rln "# guards: packages/[a-z_]*/priv"` finds only two `ops`
  tests).
- `mix format --check-formatted packages/lagrange_gen/priv/templates/subscriptions/domain.ex`:
  exits 1, wants `resource(...)`. The whole-project
  `mix format --check-formatted`: exits 0 in 9 s.
- `packages/lagrange_gen/priv/templates/.formatter.exs`:
  `import_deps: [:ash, :ash_authentication, :ash_oban, :ash_postgres, :ecto, :ecto_sql, :phoenix]`,
  `inputs: ["**/*.{ex,exs}"]`, no `locals_without_parens`; the root
  `.formatter.exs` lists `packages/*/priv/templates` in `subdirectories`.
- `packages/gatehouse/priv/githooks/pre-commit:63` (stdin check) and
  `:86` (`mix format --no-compile $clean`): the hook names files.
- History: `da94942b58`, `741a87bd08`, `cc660f5159`, `1c9d1d7079` as in
  the proposal; `git show --stat 1c9d1d7079` lists one file.
- `packages/lagrange_payments/test/mix/tasks/lagrange_payments_install_test.exs:29-30`
  and `packages/lagrange_gen/test/lagrange_gen/templates_test.exs:137`:
  two golden tests in two packages reached by one `lagrange_gen` change.

## Decisions

### D1. A reader cause on the priv selection

`tests: template_roots: ["priv/templates"]` in `.gatehouse.exs`
(`Gatehouse.Tests.Settings`), relative to a package. On the priv selection
`testing/FR-1434` adds to `Gatehouse.Tests.Closure.affected_in/3`, a
changed file under `packages/<pkg>/<root>` is looked up in an index built
while sources are scanned: each string literal of a `<pkg>` source that
names a regular file under `packages/<pkg>/<root>` maps that file to the
source. Every test whose closure holds such a source is selected with the
cause `reader`. The template stays out of `sources` and out of every key,
as `testing/FR-1434` requires. Alternative: make templates sources.
Rejected: it contradicts `testing/FR-1434` and puts template bytes into
keys of tests that never read them. Alternative: a rule per reader
function (`Template.read(:app, path)`). Rejected: the payments installer
has its own `template/2` helper; the own-package root covers both without
call analysis.

### D2. The record task reuses selection

`mix gatehouse.golden.record` asks `Gatehouse.Tests.Affected` for the
selected test files, keeps those whose source calls
`Gatehouse.Tests.Golden.check` or a local `golden/2` helper that does
(found by the same scan), and runs them with `GOLDEN_RECORD=1` through the
lane runner, one package per run. The guard is the diff's changed paths:
at least one under a template root or a source in the closure of a test it
runs.

### D3. The golden check is a source rule on the diff

The check reads the branch diff's changed `.golden` paths and the tests
the diff selects; a changed golden whose writing test (the one whose
`check/3` name and root give that path) is not selected fails. It runs
wherever the diff planner runs the affected tests, so it costs one closure
lookup, not a test run.

### D4. Explicit locals for templates

The templates' `.formatter.exs` keeps `import_deps` and adds
`locals_without_parens` for each DSL local the templates write without
parens (start: `resource: 1`; task 3.1 lists the rest by formatting each
template both ways). Alternative: drop the subdirectory and format
templates with the root rules. Rejected: the templates are plain Elixir
for a product app and should format as that app does.

### Reuse record

- The priv selection of `testing/FR-1434` in `Gatehouse.Tests.Closure`,
  `Gatehouse.Tests.Settings`, `Gatehouse.Tests.Affected`: reused; one
  settings key and one cause.
- `Gatehouse.Tests.Golden.check/3`: reused unchanged; `GOLDEN_RECORD=1`
  stays the recording switch.
- The lane runner of `mix gatehouse.affected`: reused to run the record.
- `Gatehouse.Planner.Diff`: unchanged; it keeps narrowing `format`, which
  is now safe for templates.

## Risks / Trade-offs

- [More tests selected on a template change] -> only the readers' tests;
  a template change selected 0 before, so any count is new load. The
  closure of `templates_test.exs` today is bounded by its module edges.
- [A common literal like `"index.ex"` names a template by chance] -> it is
  resolved only against the source's own package root, and an extra edge
  selects an extra test, never fewer.
- [The record task hides a real regression] -> it records only with a
  template or generator source in the diff, and the author still commits
  and reviews the golden diff.
- [The divergence has a cause other than the locals] -> task 3.1 measures
  first; S1 holds the result either way.

## Forward review

### Related changes

`mix gatehouse.openspec.related "golden template formatter affected selection record"`:
`select-tests-for-data-files-and-alarm-a-red-proof` (the selection this
extends), `select-tests-by-what-they-cover`,
`format-a-touched-file-without-compiling-the-umbrella`,
`refuse-a-commit-the-hook-cannot-format` and the generator changes named
in the proposal's Overlap.

### Options

Two-way door: a settings key, a task and a formatter list; removing them
returns today's behavior.

### Load and time budget

Closure build: one more glob and one stat per literal per source; under a
second on this tree. The record task runs only selected golden tests.

### Complexity

Linear in sources times literals, as the existing literal rule.

### Resource bounds

No new process; the record task uses the lane runner's slots.

### Recursion and re-entry

A second record run after a commit selects nothing new and records the
same bytes.

### Failure and degraded mode

A template root that matches nothing adds no file; the record task and
the check fail closed with names.

### Security and tenancy

n/a: repository files only.

### Public interface

`mix gatehouse.golden.record [--since REF]`; `tests: template_roots:`.

### Observability

The record task prints each golden written; the check names each golden
and the task to run.

### Second and third step

The hotfix gate can run the record task's guard before queueing, so a
stale golden is named on the Mac, not on 178.
