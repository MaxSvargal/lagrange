## Context

See `proposal.md`, Why. `spec_cap: 160_000` in `.gatehouse.exs` is one cap
for every living spec (`verification/FR-071`); no per-spec row exists, so a
new capability needs no row. Specs are read by id: `# protects:` lines,
`@tag scenario:` tags, `obligations.lock`,
`ops/baselines/unlinked_scenarios.baseline` and
`mix gatehouse.openspec.id_next` key on the `namespace/FR-NNN` id and read
every `spec.md`, whatever its directory. The process for moving
requirements between capabilities is the one of
`split-the-testing-spec-by-subject`: a REMOVED entry in the source's delta
that names the move, an ADDED block in the target's delta, and the archive.
Living specs change only that way.

## Goals / Non-Goals

**Goals:** `coding-loop` and `verification` far under the cap with room for
what open changes add; no citation edited or dangling; a move that is
generated and rechecked byte for byte.

**Non-Goals:** renumbering; any text change; `deployment`.

## Decisions

### D1. Ids are kept; the mapping is the identity

Each moved requirement keeps its `coding-loop/FR-NNN` or
`verification/FR-NNN` id, exactly as in
`split-the-testing-spec-by-subject` D1: the id gate reads a prefix as a
namespace (`hosting-routing` holds `routing/FR-*`), `id_next <namespace>`
scans every spec so it never reuses a number a new capability holds, and
the lock keys a row by id plus a digest of the normative text, which moves
unchanged. A requirement written after the archive may take the new
capability's own namespace (`mix gatehouse.openspec.id_next landing`); old
and new ids then share a capability, as `hosting` already does.

### D2. Grouping by subject

Each group is a subject with its own words, found by the title of every
requirement and moved whole, so no scenario of a moved requirement is left
behind. The tables in the proposal list the ids. The reading rules:

- `skill-install`, `staging-deploy`, `landing` (lane landing part) and
  `spec-process` are the groups the owner accepted by name on 2026-11-17.
  `landing` is widened to hold the base a landing lands on and the
  rehearsal and preflight in front of it, since those requirements name
  each other. `spec-process` is the 2026-11-17 list unchanged.
- The seven other names (`coder-sessions`, `loop-watch`, `loop-resources`,
  `derived-tests`, `mutation-testing`, `gate-lessons`, `boundary-compiler`)
  are new proposals. A source that moved only the four accepted groups
  would still hold about 123000 (`coding-loop`) and 120000
  (`verification`) bytes, with open changes adding to both.
- Borderline requirements stay in the source: a requirement that reads
  across two subjects (for example `coding-loop/FR-002`, one run per task
  and a batch per session) belongs to the core of the capability, which
  keeps what a change run is.

### D3. Thirty ids wait for open changes

An open change that MODIFIES a requirement this change removes would name
an id its capability no longer holds. The scan of 223de52c0 over
`openspec/changes/*/specs/**` found 19 in `coding-loop` and 11 in
`verification` inside the groups; the proposal's table names each with its
change. They stay in the source and move in a one-id follow-up when the
change that edits them archives (task 5.2), as in
`split-the-testing-spec-by-subject` D3. The scan is rerun at the start of
the apply (task 1.1), because new drafts may touch a moved id, and a hit
leaves the id in the source and adds a row to the table.

Open changes also ADD requirements to these specs (291 ADDED blocks under
`specs/coding-loop/` and 216 under `specs/verification/` on 223de52c0).
This change does not edit them: a new id is not a living requirement, so
nothing dangles, and the owning lane files it under the right capability
when it next merges `main`, guided by the `lanes.md` sentence (task 4.1).
Retargeting each by hand here would touch several hundred files for the
benefit of the lanes that own them.

### D4. The script writes the move, the check reads it back

`ops/scripts/check_split.exs` already proves a move byte for byte, but
only against `testing` and with the 26 ids of `split-the-testing-capability`
hard coded. Task 2.1 makes it read the source spec from each REMOVED
entry's id namespace and take the ids that must not move from an optional
`--keep` list. Task 2.2 adds `ops/scripts/split_specs.exs CHANGE FROM TO
ID...` (ids as numbers and ranges, for example `128-131 380 383`), which
copies each block from the living spec into the delta of `TO` and writes
the REMOVED entry into the delta of `FROM`, and refuses an id the living
spec does not hold. Generating the deltas is the only workable way to move
about 220000 bytes of text; `check_split.exs` then proves the generated
bytes equal the living ones. `split-the-testing-capability` plans a
`move_requirements.exs` for the same job; if it archives first, this
change uses that script and drops task 2.2.

### D5. The citation proof

No file is edited, so a citation can dangle only if an id leaves every
spec. After the archive, in a scratch worktree, the sorted id set of
`openspec/specs/**/spec.md` equals the base's, the lock's sorted
id-and-digest set equals the base's, and every id the citing files name
resolves through `mix gatehouse.openspec.show`.

### D6. Purposes at archive

Each new spec gets a one-sentence Purpose naming its subject, and
`mix gatehouse.openspec.lock --write` runs after it; the lock changes no
digest.

## Risks / Trade-offs

- Eleven new capability names are eleven new words every product reads in
  a spec path. The four accepted names are settled; the other seven are
  the owner's to confirm before apply (proposal, Open questions in the
  hand-back). An id is unchanged by a later directory rename.
- A group chosen by title may hide a requirement that reads across two
  subjects. `mix gatehouse.openspec.show <id>` finds it by id, and the
  scenario tags prove it moved whole.
- A reader who maps a prefix to a directory looks in the wrong file. The
  same is true of `testing/FR-*` in `gates` today. `mix gatehouse.openspec.show`
  finds the file by id.
- The numbers drift: any change that archives first changes them. The
  scripts print the size they measured and task 1.1 compares it with the
  proposal's tables.
- Open changes keep ADDING to `coding-loop` and `verification` (D3). The
  sentence in `lanes.md` and the misfiled-id report of
  `mix gatehouse.openspec.ids` are the only guards; if a source regrows
  past 120000 bytes, a further split is a change of its own.

## Migration Plan

Archive applies the thirteen deltas. In the archive commit: write the
Purpose of each new spec and run `mix gatehouse.openspec.lock --write`.
Rollback is a revert of the archive commit.
