## Context

The byte row of a spec is a reading limit: a spec is read in one sitting
and by `mix gatehouse.openspec.show`, the lock and the id gate whole.
`split-the-testing-capability` moves 26 gate requirements out of `testing`
by subject, keeps every id, and makes the move repeatable with
`ops/scripts/move_requirements.exs FROM TO ID...` and its `--check`. Its
D1, D2 and D4 are the method; this change applies it to six more specs and
adds nothing to the method.

The sizes come from a trial in a throwaway worktree: `ops/scripts/archive-
ready.sh` ran on a copy of the lane at `main` (c30956dd0) on 2026-11-06,
with the verify gate stubbed, so that all 21 changes archived, and
`mix gatehouse.openspec.bytes` read the result. The requirement sizes are
the bytes of each requirement block, title line to the line before the
next title.

## Goals / Non-Goals

**Goals:** every living spec under its row after archive, with no row
raised; every citation unchanged; the next requirement of a moved subject
lands in the new capability.

**Non-Goals:** `testing` and `gates`; renumbering; rewording.

## Decisions

### D1. The same identity mapping

Each moved requirement keeps its `<namespace>/FR-NNN` id, exactly as
`split-the-testing-capability` D1: ids are a namespace, not a directory,
`mix gatehouse.openspec.id_next <namespace>` scans every spec, and the lock
digests the normative text, which moves byte for byte. No table of
renamed ids exists, so no consumer migrates.

### D2. What moves: a subject with its own words

A requirement moves when its subject is the new capability's, by the
table in the proposal. The candidates were found by the title of each
requirement and are a proposal for the owner; two rules decided them:

- a group moves whole, so no scenario of a moved requirement is left
  behind and no requirement of the group stays in the source;
- the group is the smallest that brings its source under its row with
  at least 2000 bytes to spare, since open changes add to every one of
  these specs. `web-shell` is the exception: its six screens
  requirements are the whole of that subject and leave 1257 bytes.

`engine` needs two groups, since `flows` alone leaves 54468 bytes, over
its 54000 row.

Borderline requirements stay: `accounts/FR-010` (a person has a
language) and `FR-037` (a guidance preference) belong to the person, not to
what the platform sends; `engine/FR-419` (a request key) belongs to the
executors; `platform/FR-014` (the SDK generator and the runtime library)
belongs to the package split.

### D3. Open changes retarget their blocks, by the script

The table of D3 in `split-the-testing-capability` lists the changes whose
deltas it moves by hand. For these six specs the open changes are many (67
as of 2026-11-06), so no hand table is written. Instead:

- `ops/scripts/move_requirements.exs --check` (which `split-the-testing-capability`
  task 1.1 adds) fails when a moved requirement's living text differs from
  the delta it would write, and `mix gatehouse.openspec.ids` reports a
  change that MODIFIES a moved id as misfiled (that change's D4).
- Each change that ADDs a requirement of a moved subject is moved to the
  new capability in the change's own commit, found by running `mix
  gatehouse.openspec.ids` after this change archives, which names each
  misfiled id.

The cost is one commit per change that touches a moved subject, paid by
the lane that owns it when it next merges `main`.

### D4. Rows are written at archive

As in `split-the-testing-capability` D6: the Purpose of each new
capability, the rows at size rounded up, the lowered source rows through
`mix gatehouse.openspec.bytes --write`, and `mix gatehouse.openspec.lock
--write`, which changes no digest. The `coding-loop` row, which the archive
of `install-the-skills-into-claude-code-and-cursor` creates without one,
is written in the same commit. `coding-loop` will grow when the other
changes that define it archive, so its row is set at the size after the
last of them, not at 6814 bytes.

### D5. The duplicate draft goes

`split-the-gates-out-of-the-testing-capability` holds SCR-001, which asks
the person to split or to raise the `testing` row. The owner answered in
`split-the-testing-capability` Why (2026-11-05), so the SCR is answered
elsewhere and waits in the person's queue for nothing. Two changes name
it as an example (`list-the-persons-decisions-from-the-repository`,
`move-the-openspec-process-tasks-into-gatehouse-openspec`), so the
removal edits those lines in the same commit.

## Risks / Trade-offs

- Seven new capability names are seven new words every product reads in a
  spec path. The names are the owner's to confirm (task 1.1), and an id is
  unchanged by a rename of a directory.
- A group chosen by title may hide a requirement that reads across two
  subjects. `mix gatehouse.openspec.show <id>` and the scenario tags are
  the proof it moved whole: nothing outside the spec reads its path.
- The numbers drift: any change that archives first changes them. The
  move script prints the size it measured, and task 2.1 compares it with
  this table.
