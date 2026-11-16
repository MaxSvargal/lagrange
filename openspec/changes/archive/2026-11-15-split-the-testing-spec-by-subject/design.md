## Context

See `proposal.md`, Why. `spec_cap:` in `.gatehouse.exs` is one cap of 160000
bytes for every living spec (`verification/FR-071`); no per-spec ceiling
row exists, so a new capability needs no row. Specs are read by id: `#
protects:` lines, `@tag scenario:` tags, `obligations.lock`,
`ops/baselines/unlinked_scenarios.baseline` and
`mix gatehouse.openspec.id_next` key on the `namespace/FR-NNN` id and read
every `spec.md`, whatever its directory.

## Goals / Non-Goals

**Goals:** every spec well under the cap after archive, with room for the
requirements already drafted; no citation edited or dangling; a move that
can be rechecked byte for byte.

**Non-Goals:** renumbering; any text change; the 26 gate ids of
`split-the-testing-capability`.

## Decisions

### D1. Ids are kept; the mapping is the identity

Each moved requirement keeps `testing/FR-NNN`. The id gate reads a prefix
as a namespace (`hosting-routing` holds `routing/FR-*`, `hosting` holds
`sandbox/FR-*`), `id_next testing` scans every spec so it never reuses a
number a new capability holds, and the lock keys a row by id plus a digest
of the normative text, which moves unchanged. Alternative rejected:
`gates/FR-001`. It rewrites 241 citing files, the lock and the
baseline for a prefix nothing reads. A requirement written after this
archives may take the new capability's own namespace
(`mix gatehouse.openspec.id_next gates`); old and new ids then share a
capability, as `hosting` already does.

### D2. Grouping by subject

| Capability | Subject | Blocks |
|---|---|---|
| `gates` | a gate or hook run: lanes, passes, hand-back, trial merge, base source, machine slots, preparation | 31, 34383 B |
| `test-isolation` | what makes a test deterministic and isolated: waits, spawns, process and share lifecycle, quarantine, serial reasons, same outcome each run | 25, 35161 B |
| `test-kit` | what a test is built from: kit surface, case templates, fixtures, database case, generated-app tests, fixture product | 36, 49105 B |
| `testing` (stays) | selecting and linking tests: closure, affected run, scenario links, tiers, package and product test rules, graders and their repair | 65 of 157 |

Size after archive, with a Purpose and `## Requirements` header of about
250 bytes each, and measured on the base above: `testing` 81267 bytes,
`gates` about 34600, `test-isolation` about 35400, `test-kit` about
49400. Each is at most 31% of the cap. The 26 gate requirements of
`split-the-testing-capability` would take `testing` down to about 52000.

The ids, per capability:

- `gates`: FR-902, 903, 904, 937, 924, 925, 933, 1002, 1033-1036, 1043,
  1044, 1052-1054, 1111, 1119, 1171, 1172, 1176, 1181, 1184, 1191, 1210,
  1211, 1214-1216, 1009.
- `test-isolation`: FR-047, 052, 027-029, 038-041, 049, 050, 065-068,
  081-083, 015, 926, 905-907, 014, 013.
- `test-kit`: FR-024, 025, 019-021, 060-062, 055, 056, 063, 054, 057, 058,
  069-071, 075, 077, 078, 042, 043, 310-312, 920-922, 036, 037, 087,
  044-046, 030, 035.

### D3. Ten requirements wait for open changes

An open change that MODIFIES a requirement this change removes would name
an id its capability no longer holds. The scan of 2026-11-13 over
`openspec/changes/*/specs/**` found ten, which stay in `testing`. It was rerun on 0d7a4bad5 and over every `lane/*` branch on 2026-11-14 (including `idle-seat`, `ash-builder-calls`, `gate-hygiene`, `handback-deps`): the same ten, and no lane touches a moved id:

| Id | Open change that edits it |
|---|---|
| FR-048, FR-076 | `prevent-flaky-tests-at-the-platform` |
| FR-053 | `budget-the-ratchets-with-headroom` |
| FR-934 | `resolve-a-cloned-builds-links` |
| FR-009, FR-1112, FR-936 | `stabilize-the-loop-and-main-gate` |
| FR-923 | `speed-up-the-dev-loop` |
| FR-1003 | `prepare-a-worktree-once-per-lock` |
| FR-1013 | `remove-the-record-screen` |

When one archives, a one-id follow-up moves the requirement (FR-048, 009
to `test-isolation`; 076, 053, 1013 to `test-kit`; 934, 1112, 936, 923,
1003 to `gates`). The scan is rerun at the start of the apply
(task 1.2), because new drafts may touch a moved id.

### D4. Disjoint from `split-the-testing-capability`

That approved, unapplied change moves 26 ids to `gates`. This change
shares none of them (task 1.1 checks the sets are disjoint), so either
archives first. Both name the capability `gates`: whichever archives first
creates it and the other adds its blocks to it (the ids are disjoint, so
no block collides). The owner chose this shared home on 2026-11-13.

### D5. The citation proof

No file is edited, so a citation can dangle only if an id leaves every
spec. After the archive, in a scratch worktree, the sorted id set of
`openspec/specs/**/spec.md` equals the base's, the lock's sorted
id-and-digest set equals the base's, and every id the 241 citing files
name resolves through `mix gatehouse.openspec.show`.

## Risks / Trade-offs

- A reader who maps a prefix to a directory looks in the wrong file. →
  `mix gatehouse.openspec.show testing/FR-NNN` finds the file by id.
- The base moves before apply and a moved requirement is modified. →
  Task 1.2 rescans; a hit leaves the id in `testing`.
- A lane drafting a new test rule picks the wrong capability. → One
  sentence in the lane brief reference (task 3.1).

## Migration Plan

Archive applies the four deltas. In the archive commit: replace the `TBD`
Purpose of each new spec with one sentence naming its D2 subject, and run
`mix gatehouse.openspec.lock --write` (rows may reorder; no digest
changes). Rollback is a revert of the archive commit.
