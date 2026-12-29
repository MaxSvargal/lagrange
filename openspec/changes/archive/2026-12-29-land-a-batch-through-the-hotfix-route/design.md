## Decisions

- **Extend `Gatehouse.HotfixLand`, no second lander.** It is the one landing that ships with the `gatehouse` package, so every product has it. A run with no branch keeps its steps; only its retry is new.
- **Merge with `--no-ff`.** Rewriting generated files amends a merge at `HEAD`; on a fast-forwarded lane it would write a commit beside the lane's own.
- **Repairs come from the product's settings.** `merge_writers:` and the formatter's own inputs decide; the lander holds no list of paths.
- **The lock is a pid file in the git common directory**, the one the hand-back slots use: worktrees share it, and a dead holder's is taken over.
- **A skipped branch exits 9 after the others landed**, so a caller that reads only the status still sees it.
- **The heavy check cannot undo a landing.** Its queueing prints a line and never changes the exit status.

## Forward review

### Related changes

- `register-every-merge-driver-in-train-and-loop-clones` (`coding-loop/FR-1574`): the merges rely on the drivers it registers.
- No other open change holds `landing/FR-009`.

### Options

Two-way door: a run that names no branch keeps its steps, and dropping the branch arguments removes the batch. A second lander was the other option; it would hold the same checks twice.

### Load and time budget

One compile and one static check for the whole batch in place of one per branch. A `main` that moved repeats them, three times in all.

### Complexity

Six steps in the existing `Gatehouse.HotfixLand`, one lock and one retry; no new module.

### Resource bounds

One batch at a time per repository. The number of branches has no cap: the caller names them. A failed step prints its last 30 lines.

### Recursion and re-entry

A second landing in the same repository ends with status 4 while the first holds the lock; a dead holder's lock is taken over.

### Failure and degraded mode

A branch that conflicts is skipped and named, and the run exits 9 after the others landed. Any other red step stops before the push, so `main` is unchanged. A heavy check that cannot be queued prints a line and leaves the landing as it is.

### Security and tenancy

It pushes with the caller's own rights, fast-forward only. The `prove:` command comes from the product's committed settings. No tenant data is involved.

### Public interface

`mix gatehouse.hotfix.land [BRANCH...]`, its exit statuses, and `land: [prove: COMMAND]` in `.gatehouse.exs`.

### Observability

One line per step, with the branches merged and skipped and the queued check.

### Second and third step

None planned. Choosing the ready branches stays with the caller.
