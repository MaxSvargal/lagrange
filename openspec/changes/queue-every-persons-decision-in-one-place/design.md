## Context

`Gatehouse.OpenSpec.PersonQueue` (`list-the-persons-decisions-from-the-repository`)
computes six item types from one checkout. It reads patches from two
globs (`*/*.{patch,diff}` and `*/patches/*.{patch,diff}`), unticked tasks
by four prefixes, and closes an SCR on a `Decision:` line or a `Status:`
starting with one of five words. The orchestrator skill's
`references/questions.md` batches product questions by hand.

This change follows, by name, two drafts that live only on lanes today:
`land-every-lane-through-one-queue` (the lander) and
`see-the-unlanded-lanes` (`Gatehouse.Branches`, the unlanded-lane read).
Neither is a dependency in `.openspec.yaml`, because `depends_on` must
name a change on the tree; each is added at the trial merge that brings
it in.

## Goals / Non-Goals

Goals: one folder and manifest; one marker; one command across branches;
radius and recommendation on every item; one SCR vocabulary with a
checked decision record; a migration that leaves `main` clean.

Non-goals beyond the proposal: a web view of the queue; answering by
reply parsing (the orchestrator maps the person's reply to commands).

## Decisions

### D1 - `person/` holds every person file; the manifest is the preamble

A preamble is what the patches on `main` already carry
(`list-the-persons-decisions-from-the-repository/patches/gatehouse-exs.patch`
starts with `Recommended:`, `Closes:` and `Covers:` lines), and `git
apply` ignores text before the first `diff --git`. A separate manifest
file would drift from the patch it describes. Alternative rejected: a
`person.tsv` per change, which a lane edits in the same place another
lane does and conflicts at every merge.

### D2 - One marker, `{person: <file>}`

`{person:` is already one of the four prefixes the queue reads. Making
it name a file ties the task to a manifest that carries the radius, the
recommendation and the done state, and works on a ticked task: the
`Needs-person:` case is a ticked task whose person part is not done.
`{operator:` (`Gatehouse.OpenSpec.Status.waiting/1`) is read as a legacy
alias until the migration rewrites it; `waiting/1` then reads
`{person:`.

### D3 - Branches are read from git objects, cached per tree

For each branch, `git rev-parse <branch>^{tree}` gives a tree hash; the
reader lists `openspec/changes` with `git ls-tree -r` and reads files
with `git cat-file --batch`. The result of `PersonQueue.items/2` over a
tree is cached as JSON under `<git-common-dir>/gatehouse/person/<tree>.json`,
so a branch that did not move costs one `rev-parse`. `PersonQueue.items/2`
gains a source behaviour (`working tree` or `tree hash`) instead of
reading `File` directly. Branch selection reuses `Gatehouse.Branches`
when `see-the-unlanded-lanes` has landed; until then a private
`for-each-ref` plus `merge-base --is-ancestor` read in the same module,
replaced by that call in its landing.

### D4 - Merging items across trees

Items are keyed by their id (type and anchor, `verification/FR-1065`).
An item open on the base and absent on a lane because the lane answered
it gets the note `answered on <lane>, not landed`; an item absent on the
base and open on a lane is listed with the lane only. Recommendation
and radius come from the base when it holds the item, else from the
newest branch by tip date.

### D5 - The vocabulary and its product map

The four words are OpenSpec's own life cycle for a request. `withdrawn`
and `applied` are not states of a decision: a withdrawn request was
rejected by its author, and an applied one was accepted. `openspec:
[scr_statuses:]` is a map in the product's settings, so RESHER keeps
writing in Russian and the check reads the meaning. The decision
section's three lines are what every `## Decision` paragraph on `main`
already says in prose.

### D6 - The question

The question is text, not a form: the orchestrator sends it as one chat
message (`coding-loop/FR-123`). Ordering by radius puts what a person
must read first; the reply line makes "all as recommended" the cheap
answer.

## Reuse

- `Gatehouse.OpenSpec.PersonQueue`: extended, not replaced; its ids,
  types and `Covers:` folding stay.
- `Gatehouse.OpenSpec.Escalation.reasons/3`: unchanged, called as today.
- `Gatehouse.OpenSpec.Status`: its `renames:` mechanism for change
  statuses is the model for `scr_statuses:`; not reused directly, since
  it maps metadata keys, not file lines.
- `Gatehouse.OpenSpec.Metadata`: reads `blast_radius:` for items.
- `Gatehouse.Branches` (`see-the-unlanded-lanes`, on lanes): the
  unlanded-branch list, adopted when it lands (D3).
- `Gatehouse.Catches.path/1`: locates the common git directory for the
  cache, as `Gatehouse.OpenSpec.IdReservations` does.
- `git mv`: the migration's moves, so history follows the files.

## Enforcement

`mix openspec.check` gains two checks, `person files` and `scr status`,
each a `Gatehouse.Check` with findings naming path and fix. Both run in
`precommit` when the diff touches `openspec/changes/`, and on every
push.

## Risks / Trade-offs

- [The migration rewrites approved changes' SCRs and moves their
  patches] -> it edits no `contract.yaml`, spec or principle; SCR files
  and person files are not read-only paths. One commit per change keeps
  each revertible.
- [A lane migrates while another lane adds an old-style patch] -> the
  check reports it at that lane's trial merge with the same fix.
- [A cached tree result goes stale when the code changes] -> the cache
  key includes the `gatehouse_openspec` version.

## Migration Plan

1. Land the checks advisory (reported, not failing) with the migration
   command.
2. Run `--migrate --write` on `main`, one commit per change.
3. Turn the checks to failing in the same change's last task.
4. RESHER sets `scr_statuses:` and runs the migration through its pin.

## Open Questions

None that change the specs; the proposal's Q1 to Q4 carry recommended
answers.
