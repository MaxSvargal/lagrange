## Context

`merge_main()` of `lagrange-prepush` merges main with a fixed identity,
writes `.refreshed` on success and `.stale` with the conflicted paths on
failure (`deployment/FR-416`). A loop's archive commit renames
`openspec/changes/NAME/` to `openspec/changes/archive/DATE-NAME/`
(`packages/lagrange_loop/lib/lagrange/loop/finish.ex:60`). Git does not
follow a directory rename into a file that the other side edited, so an
edit on main is a modify/delete conflict.

## Goals / Non-Goals

**Goals:** archive-versus-edit conflicts resolve without a person, and a
train starts with main already in it. **Non-Goals:** those of the proposal.

## Decisions

**D1. One resolver, two callers.** `mix lagrange.land.resolve_archive`
runs inside a merge in progress. For each unmerged path under
`openspec/changes/NAME/` it looks for exactly one
`openspec/changes/archive/????-??-??-NAME/` on either side. Found: the
open path is removed; for a file with an edit on the other side it runs
`git merge-file` with the merge base's text as base, the archived copy
as ours and the other side's as theirs, and stages the result at the
archived path; `rehearsal.txt` keeps the archived copy. Any unclean
merge-file or any other unmerged path leaves the merge to fail as today,
naming the paths.

**D2. The script asks before aborting.** `merge_main()` calls the
resolver when `git merge` fails; if it exits 0 the merge is committed
with the same fixed identity and message; otherwise it aborts as today.

**D3. Refresh before the start.** Right before the host start the lander
fetches the remote's main, merges it with the resolver, runs
`mix lagrange.loop rehearse --stale` (which skips pure archive moves when
`coding-loop/FR-656` is in), commits the records as `refresh records for
TRAIN on main SHORT`, and pushes.

## Risks / Trade-offs

- [An edit on main to an archived change's tasks is lost] -> it is
  merged into the archived copy, and an unclean one stops the merge.
- [The local refresh takes Mac time] -> rehearsals only for the changes
  the merge made stale; heavy gates stay on the host.

## Reuse record

- `merge_main()` and its `.refreshed`/`.stale` files: extended.
- `git merge-file`: the 3-way merge.
- `rehearse --stale`: reused.

## Forward review

### Related changes

- `refresh-a-queued-prepush-on-a-moved-main` (depends: the host merge).
- `start-a-host-train-from-the-green-lanes-in-one-command` (calls D3).
- `rehearse-on-the-host-and-skip-a-pure-archive-move` (fewer records go stale).
- `rebase-a-modified-delta-at-archive` (the same 3-way method for deltas).

### Options

Two-way door: a resolver step before an abort.
Rejected: `-X ours` on the whole merge (would hide real conflicts).

### Load and time budget

Seconds per conflicted change.

### Complexity

Linear in the unmerged paths.

### Resource bounds

None beyond the merge.

### Recursion and re-entry

None.

### Failure and degraded mode

Unclean: the merge aborts as today and names the paths.

### Security and tenancy

n/a: repository files only.

### Public interface

`mix lagrange.land.resolve_archive`; one line per resolved change.

### Observability

`refresh: resolved NAME to its archive (K files merged)`.

### Second and third step

The loop's own `CHANGE: archive` commit can run the resolver when it merges main.
