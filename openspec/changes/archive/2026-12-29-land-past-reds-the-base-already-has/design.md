## Context

`Lagrange.Loop.Runner` grades a finished change with its finish gate (`finish_change/5`) and the rebased head at landing with the same gate (`land_here/3`, the `grade:` of `Lagrange.Loop.Land.queued/5`). Every red there goes to `fix/6`, the change's repair. Each run is recorded as one `gate_run` event with its tree, gate, outcome, failing steps and failed tests (`coding-loop/FR-265`, `coding-loop/FR-1925`).

## Decisions

- The base's failures are read from the `gate_run` events (the loop's own verdict record, bounded by the 14-day window and the `events_repo_root_kind_inserted_at_index`), not from the host verdict stream: they carry the failed test ids.
- A change's own runs on the base's tree do not count: a change with no diff from its base (all tasks ticked on the base) would read its own red as the base's.
- A base run is recorded as a `gate_run` of task `base`; that row is the cache per base commit, so no second store.
- The shared red keeps the base's `red:SHA` item (`coding-loop/FR-274`) open with `Inbox.open/2`, which keeps one item per key; the watch closes it on `base_green`.

## Forward review

### Related changes

`never-hold-development-on-anything-but-precommit` (`coding-loop/FR-10026`: the land queue's train red only where its base is red lands) - this change brings the same rule to the runner's finish and landing. `let-a-task-commit-pass-on-reds-its-base-already-has` (`gates/FR-1586`) does it for a lane's static steps; `attribute-repeat-failures-to-the-base` (`testing/FR-1250`) for a seed repeat; `eject-a-landings-culprit-by-its-failing-tests` and `keep-main-clean-at-each-landing` judge trains and the base, not a single change's grade.

### Options

Two-way door: the rule is one function on the finish and landing grades and can be removed alone.

Rerun the change's failing tests on the base (as `testing/FR-1250`): more precise for flaky tests, but a run per red. Comparing with one base verdict per base commit costs at most one gate per base commit, and none when the base was already graded.

### Load and time budget

At most one extra finish gate per base commit, on the gate's seat route; zero when a `gate_run` of the base's tree exists.

### Complexity

One query per red grade (one indexed read with limit 1) and one set difference.

### Resource bounds

The read is bounded by the window and limit 1; the throwaway worktree is removed after the run.

### Recursion and re-entry

The base run is not graded against a base again: `base_run/4` calls the gate directly, not `inherited/3`.

### Failure and degraded mode

A harness or capped base run is not conclusive and is not read; a red whose failures the base lacks, or with no failure named, stays the change's, as before.

### Security and tenancy

None: the loop's own store and checkout.

### Public interface

None: `Lagrange.Loop.InheritedRed` is internal; one new event kind `inherited_red`.

### Observability

The `inherited_red` event names the base commit and the shared failures; the base's `red:SHA` item stays open for the orchestrator.

### Second and third step

A repair prompt for a mixed red that names only the failures the base lacks; the task gate's `base-red` class of `Lagrange.Loop.GateClass` judged by the same rule.
