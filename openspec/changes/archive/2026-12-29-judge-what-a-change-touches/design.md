## Evidence

- gate@178, 2026-12-18, a RESHER copy at main 555bae0f5 with Lagrange by
  `LAGRANGE_PATH`: the old `mix gatehouse.openspec.check`
  (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.check.ex`)
  failed on 2424 findings in files no change of the pin raise touched.
- The same copy after this change: `--all` with no baseline counted 2480
  findings (archived ones dropped), `--baseline` wrote `openspec/check.baseline`,
  the default run printed only counts outside the diff and `openspec: clean`;
  `hold_by: owner` added to one change's `.openspec.yaml` turned it red on that
  file alone.

## Decisions

- D1. One module, `Gatehouse.OpenSpec.Scope`, holds the archive filter, the
  diff scope and the ratchet; the task, the `{:openspec, Gatehouse.OpenSpec}`
  step and `tree_check` call it, so no caller keeps its own rule.
- D2. The base is `Gatehouse.Base.ref/1`, whose fork is the merge-base with the
  base's upstream (`origin/main` on a checkout of `main`), as every other diff
  check reads it.
- D3. A finding with no file stays in the diff scope: nothing places it, and
  RESHER has none.
- D4. The baseline counts blocking findings per check module, one row each,
  zero included, so a registry check with no row is visible to a test.

## Forward review

### Related changes

`block-only-what-protects-and-warn-the-rest` classes Lagrange's gate steps by
the refusal register; a check's own level stays its `blocking?/0`.
`land-fixes-in-minutes` (`landing/FR-008`) runs `tree_check` before a landing;
this change scopes it.

### Options

Two-way door: revert the commit, and the old sweep returns. Rejected: rewriting
archived changes (history), or turning every check to warn (no new finding
would block).

### Load and time budget

The checks run once per call, as before; the diff adds one `git diff` and, per
`unlinked` finding in the diff, one `git show`.

### Complexity

Linear in findings times touched paths.

### Resource bounds

The baseline holds one row per registry check.

### Recursion and re-entry

None: the task starts no other gate.

### Failure and degraded mode

A diff git cannot take is swept whole against the baseline; without a baseline
file every blocking finding blocks, as before.

### Security and tenancy

No new input reaches a shell: refs and paths go to `System.cmd` as arguments.

### Public interface

`mix gatehouse.openspec.check --base REF | --all | --baseline`,
`mix gatehouse.openspec.tree_check SHA --base REF | --all`, the file
`openspec/check.baseline`.

### Observability

Each check prints its blocking findings and one count of the rest, with where
they are judged (`--all`, the baseline).

### Second and third step

A consumer's pin raise runs `--baseline`; the counts then only fall.
