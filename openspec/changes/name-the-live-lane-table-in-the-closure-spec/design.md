## Context

`testing/FR-001/S5` lists the files whose change selects every test file. One of the three moved.

## Decisions

### Decision 1: correct the path, keep the scenario

The scenario keeps its id, its test and its result. Only the path changes, to the file `.gatehouse.exs` and the test already name.

## Risks

None found: no code changes.

## Forward review

### Related changes

`select-tests-by-the-functions-they-reach` modifies the same requirement and gets the same path in its delta. `speed-up-the-dev-loop` is archived and stays as history.

### Options

Two-way door: one line of a spec, undone by a revert. Correct the path by an archived change, or add the old path to the `refs:` baseline. The baseline would keep a false statement in the spec.

### Load and time budget

None; no code runs differently.

### Complexity

One path in one scenario.

### Resource bounds

None; nothing is stored or started.

### Recursion and re-entry

None.

### Failure and degraded mode

None; the `spec refs` check names the line if the file moves again.

### Security and tenancy

n/a: no data or access is touched.

### Public interface

None.

### Observability

The `spec refs` step of `mix openspec.check`.

### Second and third step

The archive in the same landing, then the archive of `select-tests-by-the-functions-they-reach` with the corrected delta.
