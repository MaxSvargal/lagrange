## Context

`openspec/specs/testing/spec.md` holds 124 requirements in 160060 bytes,
over its 160000 row (`mix gatehouse.openspec.bytes`, `main` on
2026-11-05). Open changes add 63 more `testing` requirements, so raising
the row would only move the date it is crossed again. Specs are read by
id: `# protects:` lines, `@tag scenario:` tags, `obligations.lock`,
`ops/baselines/unlinked_scenarios.baseline` and
`mix gatehouse.openspec.id_next` all key on the `namespace/FR-NNN` id and
read every `spec.md`, whatever its directory.

## Goals / Non-Goals

**Goals:** `testing` and `gates` each well under 160000 bytes after
archive; no citation edited; gate rules from open changes land in
`gates`; a move that can be rerun and checked.

**Non-Goals:** renumbering; changing any requirement's text; a new
ceiling number for any other spec.

## Decisions

### D1. Ids are kept, so the mapping is the identity

Each moved requirement keeps its `testing/FR-NNN` id. The id gate already
reads a prefix as a namespace, not a directory
(`openspec/specs/hosting-routing/` holds `routing/FR-*`,
`openspec/specs/hosting/` holds `sandbox/FR-*`), and
`mix gatehouse.openspec.id_next testing` scans every spec, so it never
reallocates a number `gates` holds. The obligation lock keys a row by the
backticked id and a digest of the normative text, and the text moves byte
for byte, so no lock row changes.

The table is the full mapping; each id maps to itself:

| Id (unchanged) | Title |
|---|---|
| `testing/FR-034` | an answer to a gate action no gate declares fails at precommit |
| `testing/FR-059` | a ceiling or baseline overflow is reported and never fails a gate |
| `testing/FR-072` | prepush runs independent steps at the same time and reports as a serial run would |
| `testing/FR-073` | prepush records passes under the tree it started on |
| `testing/FR-074` | a test held by a tier's gate lane runs once per prepush |
| `testing/FR-079` | the repeat check runs the branch's own tests after the suites and tells load from order |
| `testing/FR-291` | the surface gate counts every configuration and OS-environment read |
| `testing/FR-292` | a tooling variable has one name |
| `testing/FR-293` | a product's references to internal framework modules only fall |
| `testing/FR-294` | every package ships its usage rules |
| `testing/FR-295` | the products are built at Lagrange HEAD |
| `testing/FR-297` | dependency advisories are gated against an accepted list |
| `testing/FR-298` | requirement ids cited in source are held by a spec |
| `testing/FR-299` | complexity is ratcheted per package |
| `testing/FR-300` | deprecations expire |
| `testing/FR-301` | the codemap table is generated |
| `testing/FR-302` | a maintenance pass stays local |
| `testing/FR-303` | a stale baseline or ceiling row fails the gate |
| `testing/FR-306` | a new uncalled public function fails at the commit that adds it |
| `testing/FR-307` | declared and used registry keys agree |
| `testing/FR-309` | the framework tree names no old product |
| `testing/FR-901` | the test and gate load is sized from the machine it runs on |
| `testing/FR-908` | child VMs of a gate do not busy-wait |
| `testing/FR-909` | a worktree reuses the main checkout's dependency builds |
| `testing/FR-919` | a row that covers nothing fails the gate |
| `testing/FR-935` | heavy runs on one machine take turns |

Alternative rejected: renumbering to `gates/FR-001`..`026`. It edits 32
tagged test files, the lock, the baseline and every doc that cites a
number, and gains a prefix that matches the directory, which nothing
reads.

A requirement first written after this change archives takes a
`gates/FR-NNN` id (`mix gatehouse.openspec.id_next gates`). Old and new
ids then share the capability, as `hosting` already does.

### D2. What moves: the subject is the gate, not the test

A requirement moves when its subject is one of:

- a gate step;
- a ratchet, ceiling or baseline row;
- a hook;
- the machinery that runs them: lanes, canary, preparation, machine
  turns.

It stays when its subject is:

- a test, a suite or a case;
- the test kit;
- what a test may do.

Borderline cases stay in `testing`:

- `FR-016`, `FR-050`, `FR-081` and `FR-085` count tests, and a test is
  their subject.
- `FR-296` and `FR-304` are tenant proofs.
- `FR-001` to `FR-004` and `FR-064` select tests.

The 26 in D1 meet the rule. The other 98 stay, so `testing` falls to
130440 bytes and `gates` holds 29620 bytes of requirements plus its
header, both measured with the move script against `main` on
2026-11-05.

### D3. Open changes put their gate requirements in `gates`

52 of the 63 requirements that open changes add to `testing` meet D2.
Each such change moves those blocks verbatim from its
`specs/testing/spec.md` to a `specs/gates/spec.md` of its own, under the
same `## ADDED Requirements` heading:

| Change | Ids to `gates` |
|---|---|
| `close-the-push-guard-and-worktree-gaps` | FR-1040 to FR-1046 |
| `close-the-ratchet-and-surface-follow-ups` | FR-1049 |
| `freeze-the-platform-foundations` | FR-942, FR-943, FR-944 |
| `give-every-ratchet-an-owner-and-an-end` | FR-929, FR-930 |
| `hand-back-a-lane-after-a-trial-merge` | FR-1033 to FR-1036 |
| `keep-one-copy-of-the-tooling` | FR-927 |
| `make-the-gates-agree` | FR-938 to FR-941, FR-1007 |
| `name-the-load-flakes-and-fix-them-at-their-causes` | FR-1048 |
| `prepare-a-worktree-once-per-lock` | FR-1028 |
| `prepare-the-checkout-a-session-opens` | FR-1002, FR-1003 |
| `protect-the-dev-machine` | FR-945, FR-946, FR-1008 |
| `ratchet-product-lines-per-declaration` | FR-1015, FR-1016 |
| `run-fewer-quieter-gates-within-a-budget` | FR-1029 to FR-1032 |
| `schedule-the-debt-before-its-dates` | FR-1050, FR-1051 |
| `specify-the-core-before-more-tooling` | FR-931, FR-932 |
| `spend-fewer-heavy-runs` | FR-1004, FR-1005, FR-1006 |
| `stop-a-push-that-breaks-a-product` | FR-1026, FR-1027 |
| `stop-the-gates-reporting-green` | FR-923, FR-924, FR-925, FR-933 |
| `tighten-ratchets-and-produce-derived-files` | FR-1037, FR-1038, FR-1039 |

All ids in the table carry the `testing/` prefix. These stay in
`testing`: FR-086, FR-305, FR-926, FR-928, FR-1009, FR-1012, FR-1013,
FR-1014, FR-1017, FR-1025 and FR-1047.

Moving a block between two delta files of one change changes no text,
no id and no scenario, so the change's proposal, contract and approval
still describe it. A change that has already archived its block into
`openspec/specs/testing/spec.md` is moved by D4 instead.

### D4. One script moves the blocks and checks the move

`ops/scripts/move_requirements.exs FROM TO ID...` reads
`openspec/specs/FROM/spec.md` and writes this change's two deltas: the
named blocks verbatim as ADDED under `specs/TO/`, and a REMOVED entry
for each under `specs/FROM/`. It also writes `proposed/contract.yaml`
from the `@tag scenario:` tags under `packages/` and `ops/`. With
`--check` it writes nothing and exits non-zero when a delta differs from
what it would write.

The script, not hand copies, answers the race with changes that modify
a moved requirement, and `depends_on` fixes the order.
`give-every-ratchet-an-owner-and-an-end` (`FR-059`),
`run-the-products-suites-in-the-canary` (`FR-295`) and
`speed-up-the-dev-loop` (`FR-295`, `FR-901`, `FR-935`) archive first;
this change depends on them, and its `specs/gates/spec.md` carries their
text. `budget-the-ratchets-with-headroom` (`FR-059`),
`close-the-ratchet-and-surface-follow-ups` (`FR-298`) and
`tighten-ratchets-and-produce-derived-files` (`FR-301`) archive after it
and depend on it.

- If such a change archives first, the living text changed. `--check`
  then fails, and the move is rerun before this change archives, so
  `gates` receives the new text.
- If this change archives first, that change's MODIFIED block names an
  id its capability no longer holds. `mix gatehouse.openspec.ids`
  reports it as misfiled. In the archive commit the block moves to that
  change's `specs/gates/spec.md`.

The same holds for `prepare-a-worktree-once-per-lock`, which modifies
`FR-1003` after D3 sends it to `gates`.

### D5. `FR-305` waits

`declare-the-public-surface-in-one-place` removes and re-adds
`testing/FR-305`. If this change also added it, two changes would claim
one id, which the id gate refuses. `FR-305` meets D2, so it moves once
that change archives, by a follow-up run of the script with the one id.

### D6. Archive writes what lanes may not

`openspec/specs/**` is read-only to lanes, so these steps belong to the
archive commit, like every archive:

- The `gates` Purpose. Archive writes `TBD` there, so the Purpose is
  replaced with one sentence naming the D2 subjects.
- A `bytes.ceiling` row for `gates` at its size rounded up, and the
  `testing` row lowered by `mix gatehouse.openspec.bytes --write`.
- `mix gatehouse.openspec.lock --write`. Rows may reorder, but no digest
  changes.

## Risks / Trade-offs

- Two directories hold `testing/` ids, so a reader who maps a prefix to
  a directory looks in the wrong file. The cost is one search;
  `mix gatehouse.openspec.show testing/FR-NNN` finds the file by id.
- D3 asks 19 changes to move blocks. A change that archives before it
  moves its block still lands in `testing`. The follow-up run of D5 then
  takes its ids too, so the cost is one more script run.
- The 63 open additions put about 13 KB of stays in `testing` and about
  60 KB of gate rules in `gates` once all archive (an estimate from the
  per-requirement average). Both stay under 160000.
