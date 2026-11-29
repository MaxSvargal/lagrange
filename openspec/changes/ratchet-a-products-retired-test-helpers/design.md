## Context

RESHER asks for this check (219, P1) so that moving its tests onto the
kit ends: each helper that 207 or 190 retires keeps a row that only falls,
and a new or changed test file may not add a call even when another file
lost one. The check belongs beside the other suite checks so that any
product holds its own list, as RESHER 219 D1 decided.

## Decisions

### D1. Where the list and the rows live

The list is `tests: [retired_helpers: [{key, matcher, replacement}]]` in
`.gatehouse.exs`; it changes no test key, so `Gatehouse.Tests.Settings`
leaves it out of the digest. The rows are `retired_helpers.ceiling` beside
`test.ceiling`, one `<key> <count>` per line, a comment for a row not yet
switched on. A row keyed by the list's key keeps the list and the counts in
one diff a person reads.

Rejected: rows in `test.ceiling`. `SuiteChecks` reports a row there no
check reads (`testing/FR-303`), and a product's own `test.ceiling` tests
(RESHER `serial_reasons_test.exs`) read it whole.

### D2. Matchers

- `{:call, name}` or `{:call, Alias, name}`: a call written `name(...)`,
  `x |> name(...)` or `Alias.name(...)` (the alias's last segments).
- `{:call, name, first: atom}`: as above, and the first literal atom among
  the arguments is `atom` (`with_app_env(context, :navigation_areas, ...)`).
- `{:defp, name}`: a `defp name` definition in the test file.
- `{:use, Alias}`: a `use Alias` line.
- `%Regex{}`: each matching line, for what the forms above miss.

Calls are read from the quoted file (`Code.string_to_quoted/2` with
columns), so a heredoc or a comment does not count; a file that does not
parse falls back to the regex of the name.

### D3. Findings

1. Count over row: `<key>: <count> calls > row <row> in retired_helpers.ceiling; use <replacement>`.
2. A changed or added test file whose calls of an active row's helper
   exceed the same file's on the base (`Gatehouse.Base.ref/1`): one finding
   per added call line, `<file>:<line> calls <key>; use <replacement>`. The
   lines are those beyond the base's count, last first.
3. A row above the base's row without `# change: <id>`: `<key>: row raised
   from <old> to <new> without # change:`.
4. A row above the count: reported (`report: true`), `<key>: lower the row
   to <count>`, so a product sees the fall without a gate failing on it.

### D4. Step

`retired_helpers` joins the product preset's precommit after `ceilings`.
It runs whole when `.gatehouse.exs`, `retired_helpers.ceiling` or a test
file changes; otherwise it is skipped. Lagrange's own `ops` gate reaches it
through `SuiteChecks.report/2`.

## Evidence

- `packages/gatehouse/lib/gatehouse/tests/suite_checks.ex:13`: the checks
  list; `:41` `checks/0`, which RESHER 219 task 1.0 reads.
- `packages/gatehouse/lib/gatehouse/tests/suite_checks.ex:54`: `:stale`
  reads `test.ceiling` rows; `:210` `over/2` judges package-wide counts.
- `packages/gatehouse/lib/gatehouse/tests/suite_checks.ex:235`: `report/2`
  runs every check of the list for each Lagrange package.
- `packages/gatehouse/lib/gatehouse/tests/settings.ex:91`: the `tests:`
  keys; an unknown key fails `Keyword.validate!/2`.
- `packages/gatehouse/lib/gatehouse/bookkeeping.ex:17`: the keyed ceiling
  kinds by default.
- `packages/gatehouse/lib/gatehouse/ceilings.ex:49`: `raises/2`, how a
  ceiling raise is judged against the base.
- `packages/gatehouse/lib/gatehouse/preset.ex:5`: the product precommit.
- RESHER `resher@0586cedac9bc:openspec/changes/219-hold-new-tests-on-the-platform-kit/design.md:111-131`
  (21 rows, counts by search), and `resher@0586cedac9bc:test.ceiling:2`
  (`sync 87`, the only row there today).
