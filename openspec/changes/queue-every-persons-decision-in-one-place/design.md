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


## Implementation decisions

Taken while applying the change, without a question to the person.

- I1 (D3) A branch's change folders are extracted with `git archive`
  into a temporary directory, not read with `git cat-file --batch`:
  `PersonQueue.items/2` then reads files as it does on a checkout,
  through its `scope:`, `settings:` and `applied?:` options, and no
  source behaviour is needed. A patch is checked against a temporary
  index of the tree (`GIT_INDEX_FILE`, `git apply --cached --reverse
  --check`), so no index, ref or worktree file changes.
- I2 (D3) The cache key is the tree hash and a digest of the compiled
  reader modules, which changes with the code where a package version
  might not.
- I3 Ownership and deadline items describe the repository, not a
  change; they are read from the checkout and carry its branch name.
- I4 (D3) Branch globs come from `.gatehouse.exs` `lanes: [branches:]`
  (default `lane/*` and `loop/*`), read leniently because
  `start-and-hand-back-a-lane-by-command` adds other `lanes:` keys.
  `Gatehouse.OpenSpec.PersonBranches` keeps the private branch read
  until `Gatehouse.Branches` lands.
- I5 (D4) The `answered on <lane>, not landed` note is set only when
  the lane's tree holds the item's anchor file, so a lane cut before
  the item existed does not claim to have answered it.
- I6 A person file's reason is the text of the task whose marker names
  it; `Recommended: none` counts as no recommendation, so the item is
  listed under `needs a recommendation`.
- I7 The text listing compacts a branch list longer than four to the
  first three and a count.
- I8 (FR-1120) A folded item takes the most severe radius of itself and
  the items it covers.
- I9 (FR-1121) The `scr status` and `person files` checks land advisory,
  per the Migration Plan; task 5.3 turns them failing after the
  migration runs on `main`.
- I10 (FR-1121) The queue's SCR command is `mix gatehouse.needs_person
  --accept <path>`, which sets `Status: accepted` and writes or fills
  the decision section; an SCR whose status maps to one of the four
  words is open only when it is `proposed`, and one without a known word
  falls back to the earlier `Decision:` rule.
- I11 (FR-1122) `--write` refuses while the changes folder holds
  uncommitted edits, then commits each change's edits by explicit paths.
  A moved patch's manifest gains `Recommended: none` and the change's
  `Blast-radius:` when they are missing, so the check passes after the
  move. A `## Decision` section without a `Status:` line is read like
  `decided`; its first word `rejected` maps to `rejected`.
- I12 (FR-1122) On a ticked task, a legacy prefix or heading marker that
  names no file is dropped, since the task is done; a `Needs-person:`
  note and a `{person:` marker naming no file always become a person
  file, since D2 reads them as a person part still open. A new action
  carries the task's own `Recommended:` and `Command:` notes when it has
  them, and otherwise `Recommended: none` and a `Command:` that says to
  add the `Done:` line by hand.
- I13 `Gatehouse.OpenSpec.Escalation` reads patch targets under
  `person/` and `patches/` as well as at the change folder's top, so a
  moved principles or settings patch still keeps the approval with the
  person.
- I14 Tasks 5.2 and 5.3 stay open in this lane: the lead's brief
  forbids a migration run that rewrites the other changes on this
  branch, so `--migrate` ships with tests on fixtures, and the run on
  `main` and the switch to failing are handed back as person items with
  the dry-run listing. 5.3 depends on 5.2, since the checks would fail
  `main` before the migration.
- I15 Tasks 1.2, 2.1 and 2.2 share one `mix precommit` run and one
  commit, because the queue reader of 1.2 and the branch reader of 2.x
  change the same module and another session ran heavy gates on the
  same machine; every later task has its own run and commit.
- I16 The migration tests date their fixture decisions far from the
  current date, so a decision dated by the clock instead of by its text
  cannot pass by coincidence.
- I17 The listing and the question live in `PersonQueue.Render`, and the
  migration in `PersonMigration` with `PersonMigration.Scr` and
  `PersonMigration.Tasks`, so every module of the package stays under
  the complexity ceilings it had before this change.
- I18 (D3) The tree cache key digests every module whose code shapes an
  item, `ScrStatus`, `Tree` and `Metadata` included, so a change to the
  status reading cannot serve stale items.
- I19 This repository's `mix openspec.check` is the gate list of
  `ops/lib/gates.ex`, not `Gatehouse.OpenSpec.checks/0`, so `person
  files` and `scr status` are steps there too, with their fixes in
  `docs/agents/gates.md`; both report and pass until task 5.3.
- I20 A new person action's file name keeps the words inside code spans,
  so the task text Sign the `gh` CLI in names `sign-the-gh-cli-in-on`.
