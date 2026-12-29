## Context

`UnrelatedReds.reached/3` asks which red files the diff from the base
reaches. `judge/4` excuses an unreached file with an earlier unreached red on
another tree. On `main` the base is `origin/main` at the commit under proof
(log of 1ba46234f, line 101), so nothing is ever reached.

## Decisions

1. **An empty diff reaches every file.** With no diff there is no unrelated
   change to excuse a red by. The rule sits in `reached/3`, where an
   unreadable diff already reaches every file.
2. **The diff decides, not the branch name.** A lane cut from `main` with
   edits not yet committed has a diff and keeps its excuse. A proof stays
   correct when `main` moves while it runs, because the diff starts from
   where HEAD left the base.
3. **Old records stay.** A record written by a proof of `main` still excuses
   a lane whose diff misses the file. The proof of `main` counts that file,
   so it cannot hide. A lane is held by its own reds only.
4. **No new gate step.** The proof, its bisect and the repair session exist.
   They lacked the true list.

## Risks

- The next proofs of `main` are red for more files. Landing does not wait on
  them, and the repair session lands through `main`'s own red
  (`coding-loop/FR-1968`).

## Forward review

### Related changes

Amends `testing/FR-2080` of `19abd41836`. Feeds the repair of
`coding-loop/FR-2230`. `keep-one-flake-ledger-and-owned-quarantines` covers tagged
quarantines, not this record.

### Options

Two-way door: one clause. An expiry date on each excuse was the other way. It
would hide a red on `main` until the date.

### Load and time budget

None. The clause runs once for a red run, after the diff is read.

### Complexity

One clause in `reached/3`. The list of red files is bounded by the run's test files.

### Resource bounds

No new file or process. A proof of `main` writes the same records as before, marked as reached.

### Recursion and re-entry

None. The function reads one diff and starts nothing.

### Failure and degraded mode

An unreadable diff keeps its rule, every file counts. A red file the repair session cannot fix stays on the list.

### Security and tenancy

None. The records hold test names and messages.

### Public interface

None. `UnrelatedReds` is internal. The printed lines keep their form.

### Observability

The proof of `main` names each red file, and `lagrange-green-failed` names the proof.

### Second and third step

A record a passing run lifts, so `mix gatehouse.quarantine` lists only files still red.
