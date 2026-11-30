## Context

See proposal.md - Why. `Gatehouse.OpenSpec.Renumber` has two entries
today: `run/3` for the hand-back's trial merge (`verification/FR-1031`)
and `change/3` for one draft on demand (`verification/FR-1382`). Both
select files by name (`branch_files/4`, `lane_files/4`) and replace the id
in the whole file.

## Best practices applied

- **Rename by reference, then verify by search.** A refactoring tool
  rewrites every reference it can resolve and then proves the old name is
  gone; it does not trust its own selection. FR-9107 is that second pass.
- **Derived files are regenerated, never hand-edited.** The archive index
  and the obligation lock each have one writer; a text edit can drift from
  what the writer renders and is caught later by `verification/FR-072` or
  `FR-075`. The task runs the writers.
- **Published identifiers are immutable.** An id on the base is a promise
  others cite; only the branch's own, unlanded lines move (the base check
  of FR-9106).
- **Fail closed, leave evidence.** A refusal writes nothing; a leftover
  after writing leaves the rewritten files in place and names each line, so
  the author sees what moved and what did not.

## Evidence

Read 2026-12-01 in the worktree at `lane/drafts-1201` (base `c612414313`):

- `4e70c1aa60` (dev1 `hotfix/realllm-1130`, not on main): 22 files, 52
  lines changed, subject "Renumber the no-real-turn requirement to
  coding-loop/FR-1972". Its parent's
  `openspec/specs/coding-loop/spec.md:1309` declares
  `coding-loop/FR-1968` "no gate, land, finish, prepush or train starts a
  real agent turn"; the base's
  `openspec/changes/make-the-land-queue-the-one-landing-path/specs/landing/spec.md:41`
  declares the same id for "one record of main lets a batch land through
  main's own red" (approved, drafted in `b0c2b035a9` on 2026-11-30).
- MEASURED 2026-12-01: `git merge-tree --write-tree --name-only c612414313 4e70c1aa60^`
  printed a tree id and no conflicted path: the collision is invisible to
  git.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex:83-89`:
  `draft/2` refuses every status but `draft`.
- `renumber.ex:102`: `branch_files/4` drops every path under the OpenSpec
  directory outside the change itself.
- `renumber.ex:177-179`: `replace/2` rewrites the whole text of a file.
- MEASURED 2026-12-01: replaying the hand merge `bc71168d02` (parents
  `4dabe488f3`, `45c94a4bbe`) in a scratch worktree with the
  `bookkeeping` driver registered auto-merged
  `openspec/specs/obligations.lock` and left only
  `openspec/specs/platform/spec.md` in conflict. So the derived files do
  not need a new driver; they need the writers after a rename.

## Decisions

### D1. Lines, not files

The id mode computes the branch's added lines from
`git diff --unified=0 MERGE_BASE` and replaces the id only on those lines.
A file the base and the branch both write (the living spec) keeps the
base's lines. Alternative: whole-file replace as `change/3` does. Rejected:
on 2026-11-30 the base's approved change already held the id, and a living
spec that held both would have moved the base's requirement too.

### D2. Which holder is published

The branch's holder of OLD is the change or spec heading the branch added
with OLD. It is published when `git cat-file -e BASE:PATH` finds its
archive directory, or when the base's tree holds the same heading line,
or when the holder is an open change past `draft` on the base. Published
holders are refused (FR-9106/S2); the approved path is
`renumber-approved-ids-through-a-proposed-contract`.

### D3. Reserve before writing

NEW comes from `IdNext.reserve/4` (or `IdNext.claim/3` for `--to`) before
the first write, as `change/3` does, so a refusal of the reservation
leaves no file touched.

### D4. Writers after the text

After the text pass the task calls `ArchiveIndex.write/1` and
`ObligationLock.write/1`, so the derived rows follow the moved headings.
The lock's other rows are unchanged because the branch's specs and lock
agreed before (its commit gate checks it).

### D5. The leftover pass

The same added-line set is read again with the whole-id pattern of
`replace/2`. Lines in a `contract.yaml` of an open change past `draft`
were skipped by D1 (read-only, Principle X) and are reported here with the
proposed-contract path. Then `Ids.collisions/1` runs on the tree.

### Reuse record

- `Gatehouse.OpenSpec.Renumber` (`replace/2`, `git/2`, the reservation of
  `change/3`): reused; the id mode is a third entry.
- `Gatehouse.OpenSpec.IdNext.reserve/4` and `claim/3`: reused for NEW.
- `Gatehouse.OpenSpec.Ids.collisions/1`: reused for the final check.
- `Gatehouse.OpenSpec.ArchiveIndex.write/1`,
  `Gatehouse.OpenSpec.ObligationLock.write/1`: reused as the writers.
- `Gatehouse.MergeDrivers` (`regenerate`): not used; it rewrites files
  marked `merge=regenerate` after a merge, and these two files are marked
  `merge=bookkeeping`.
- `Gatehouse.SourceRules.listed/3`: not used; it selects files, and D1
  selects lines.

## Risks / Trade-offs

- [A branch that copied a base line verbatim] -> the copy is an added
  line and moves; the base's original does not. The leftover pass then
  reports nothing, which is right: the copy is the branch's.
- [The writers rewrite more than the moved rows] -> only when the
  branch's lock was already stale; its commit gate would have failed
  first. The task prints the writers' changed row count.
- [An id written in a binary or generated file] -> not an added text
  line; the leftover pass cannot see it either. None today.

## Forward review

### Related changes

`mix gatehouse.openspec.related "renumber requirement id archived branch merge driver regenerate derived index obligation lock"`:
`register-every-merge-driver-in-train-and-loop-clones`,
`write-the-archive-index-where-a-change-is-archived` and
`renumber-approved-ids-through-a-proposed-contract` are named in the
proposal's Overlap; `verification/FR-072` and `FR-075` are the checks the
writers keep green.

### Options

Two-way door: one new mode of an existing task; dropping it leaves
`change/3` as it is.

### Load and time budget

One `git diff` and one pass over the added lines; under a second for the
22 files of `4e70c1aa60`.

### Complexity

Linear in the branch's added lines.

### Resource bounds

No process beyond `git`; no file outside the worktree.

### Recursion and re-entry

A second run finds OLD in no added line and refuses with "nothing to
move", writing nothing.

### Failure and degraded mode

A refusal writes nothing; a leftover exits non-zero with the files
written.

### Security and tenancy

n/a: repository text only.

### Public interface

`mix gatehouse.openspec.renumber --id OLD [--to NEW] [--base REF]`; the
`CHANGE` form is unchanged.

### Observability

The `OLD is now NEW` line, and the leftover list.

### Second and third step

The hand-back's trial merge can call the id mode for an archived holder
instead of failing, once a person decides it may.
