## Context

The runner finishes a change only when every task is ticked or deferred (`coding-loop/FR-2635`); a task held on another change keeps it open, and its dependents wait on the archive. The readonly step already passes a staged archive judged against the fork (`verification/FR-9155`), but not an archive commit whose moved files or specs differ from the fork.

## Decisions

- Only held tasks move. A `{later:}` task stays listed in the archived change, as `verification/FR-9167` asks; a change with only deferred tasks left already archives.
- The follow-up is a draft with `skip_specs: true`, `depends_on` the holders, and the original metadata otherwise; the orchestrator approves it like any draft.
- The move is recorded as the `followup` event the watch's backlog limit already reads (`coding-loop/FR-041`).
- The status reason is the last finish event of each change, read in one query with `DISTINCT ON (change)` over the `(repo_root, kind, inserted_at)` index.
- An archive commit is judged by replaying `Gatehouse.OpenSpec.Archive` on its parent, so a base that moved since the fork does not make it a finding.

## Forward review

### Related changes

- `defer-task-depth-and-whole-changes` (`verification/FR-9167`, `coding-loop/FR-2635`): its deferral is kept; this change adds the held case.
- `pass-an-archive-move-through-the-readonly-step` (`verification/FR-9155`): extended to an archive commit.

### Options

Two-way door: the split and the status block can be removed; a written follow-up draft stays an ordinary draft.

### Load and time budget

One extra store read per finished change in the runner's finish and one query for status; the readonly exemption replays one archive per archive commit in the range, only when a read-only path is otherwise a finding.

### Complexity

One module's two functions, one runner clause, one status block, one function in `Gatehouse.OpenSpec.ArchiveMove`.

### Resource bounds

The status query is bounded by the archive-ready changes and six kinds; the replay copies the OpenSpec tree to a temporary directory it removes.

### Recursion and re-entry

A follow-up of a follow-up takes the next free name; a refused commit is undone and recorded, and the next run tries again.

### Failure and degraded mode

A refused follow-up commit resets the worktree and records `rest_refused`, which status shows; a failed replay passes nothing and the readonly step judges as before.

### Security and tenancy

The readonly exemption passes only bytes the archive tool writes from the parent tree; any other edit is still refused (`verification/FR-9202/S2`).

### Public interface

`Lagrange.Loop.Status.archive_ready_lines/1`, `Lagrange.Loop.Followup.rest/2` and `write/5`, `Lagrange.Loop.Blocked.change_holds/2`; the `Archive-ready:` block of `mix lagrange.loop status`.

### Observability

The `followup` event names the draft, the tasks and the holders; status names each archive-ready change and its reason.

### Second and third step

Show the archive-ready block in `mix gatehouse.brief`.
