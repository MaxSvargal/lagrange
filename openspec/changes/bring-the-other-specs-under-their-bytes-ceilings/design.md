## Context

The byte cap of a spec is a reading limit: a spec is read in one sitting
and by `mix gatehouse.openspec.show`, the lock and the id gate whole.
`split-the-testing-capability` moves 26 gate requirements out of `testing`
by subject, keeps every id, and makes the move repeatable with
`ops/scripts/move_requirements.exs FROM TO ID...` and its `--check`. Its
D1, D2 and D4 are the method; this change applies it to six more specs and
adds nothing to the method.

The sizes were measured on this tree (`0d7a4bad5`, 2026-11-14) with `wc -c`
on each living `spec.md` and an awk pass over the requirement blocks. The
requirement sizes are the bytes of each requirement block, title line to
the line before the next title. The 2026-11-06 figures came from a trial
archive and are superseded. The per-spec rows of the old byte ceiling no
longer exist; the one cap is `spec_cap: 160_000` in the gatehouse config.

## Goals / Non-Goals

**Goals:** every living spec under the cap after archive, with the cap
not raised; every citation unchanged; the next requirement of a moved subject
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
- the group is the smallest that leaves its source with ample headroom
  under the cap, since open changes add to every one of these specs.
  `web-shell` is the exception: its six screens requirements are the
  whole of that subject.

`engine` has two groups, `flows` and `artifacts`; each is a subject on its
own, and `engine` is under the cap with both in place.

Borderline requirements stay: `accounts/FR-010` (a person has a
language) and `FR-037` (a guidance preference) belong to the person, not to
what the platform sends; `engine/FR-419` (a request key) belongs to the
executors; `platform/FR-014` (the SDK generator and the runtime library)
belongs to the package split.

### D3. Open changes retarget their blocks, by the script

The table of D3 in `split-the-testing-capability` lists the changes whose
deltas it moves by hand. For these six specs the open changes are many (127
change-spec pairs on 2026-11-14), so no hand table is written. Instead:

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

### D4. The Purpose is written at archive

As in `split-the-testing-capability` D6, minus the rows, which no longer
exist: the Purpose of each new capability, and `mix gatehouse.openspec.lock
--write`, which changes no digest. The single `spec_cap` covers every new
capability, so no row is written and none is lowered.

### D5. Ordered after `keep-only-shared-utilities-in-the-web-kit`

Both changes edit `specs/web-shell/`. This change moves `FR-410` and
`FR-425` to `FR-429`; that one adds `FR-413` to `FR-415` and `FR-418`, and
its stage 2 change adds `FR-416` and `FR-417`. The 2026-11-06 draft named
`FR-413` to `FR-417` as the screens requirements; those ids were taken by
the wording change, and the screens requirements were renumbered to
`FR-425` to `FR-429`. Task 2.1 runs only after the wording change has
archived, so the move script reads a settled `web-shell` spec.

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
