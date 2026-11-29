## Context

A change's `specs/CAP/spec.md` holds `## MODIFIED Requirements` blocks,
each a whole requirement with its scenarios. `openspec archive` swaps the
living block for it by the requirement header. Gatehouse already parses
deltas and living specs by requirement id.

## Goals / Non-Goals

**Goals:** a delta written against an older living text lands its own
edit without undoing others. **Non-Goals:** those of the proposal.

## Decisions

**D1. The base is the text the delta copied.** The commit that last
wrote the delta file (`git log -1 --format=%H -- PATH`) is when its
author last saw the living text; the living block at that commit is the
base. When that commit's tree lacks the block (the requirement was added
by a change archived later), the base is the living block at the delta
file's first commit; when both lack it, it is a named conflict.

**D2. `git merge-file` on the block's lines.** Ours the delta block,
base and theirs the two living blocks, `--diff3` markers kept only for
the refusal text. Scenario ids are lines like any other.

**D3. Refuse by name.** Output:
`rebase_deltas: CHANGE: coding-loop/FR-246: conflict in lines A-B` with
the three versions of the hunk, and exit 1; nothing is written.
`REMOVED in living` and `renamed in living` are conflicts too.

**D4. Run before every archive.** `Finish.archive/3` and the lander's
archive step call it first; a refusal is the archive's failure, so the
change is not archived with a stale block.

## Risks / Trade-offs

- [A wrong base after a squash] -> D1 falls back and, when no base can
  be found, refuses instead of guessing.
- [A clean merge that reads wrong] -> the archive commit shows the
  rewritten delta block in its diff for review.

## Reuse record

- Gatehouse's delta and requirement parsers: reused.
- `git merge-file`: the merge.
- `Finish.archive/3`: one step added.

## Forward review

### Related changes

- `give-each-capability-an-owner` (`verification/FR-1137` detects the overlap this resolves).
- `check-the-archived-tree-before-an-archive` (`verification/FR-1301`; a natural caller).
- `write-the-archive-index-where-a-change-is-archived` (same archive commit).
- `merge-an-archived-change-over-a-moved-main` (same 3-way method for change files).

### Options

Two-way door: a pre-archive step that only writes the change's own delta.
Rejected: rewrite deltas when a dependency archives (touches changes not being archived).

### Load and time budget

Git reads per MODIFIED block: well under a second each.

### Complexity

Linear in the MODIFIED blocks.

### Resource bounds

None beyond git.

### Recursion and re-entry

Idempotent: a rebased block has base equal to theirs on the next run.

### Failure and degraded mode

Any error is a refusal; the archive does not run.

### Security and tenancy

n/a: repository files only.

### Public interface

`mix gatehouse.openspec.rebase_deltas CHANGE`.

### Observability

One line per rewritten or conflicting block.

### Second and third step

`mix openspec.check` can warn on a MODIFIED block whose base is behind the living text, before the archive.
