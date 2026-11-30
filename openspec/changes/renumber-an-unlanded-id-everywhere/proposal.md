## Why

On 2026-11-30 two branches held `coding-loop/FR-1968` for two different
rules: `make-the-land-queue-the-one-landing-path`, approved and on main,
and the archive `2026-11-30-take-real-agent-turns-off-the-landing-path` on
the unlanded branch `hotfix/realllm-1130`. Git merged the two without a
conflict: `git merge-tree --write-tree c612414313 4e70c1aa60^` writes a
clean tree (MEASURED 2026-12-01), so the second holder was found only by
the id check. The orchestrator then moved the branch's id to `FR-1972` by
hand in commit `4e70c1aa60`: 22 files, among them the archive directory,
the living `openspec/specs/coding-loop/spec.md`, the obligation lock,
`openspec/changes/archive/INDEX.tsv`, two SCRs of other changes, one other
change's spec, `ops/lib/land.ex`, `ops/lib/land_batch.ex`, two
`lagrange_host` scripts, `rehearsal.ex`, `runner.ex` and five tests.

`mix gatehouse.openspec.renumber CHANGE` (`verification/FR-1382`) could
not do it, for three reasons in its code:

- it refuses any change past `draft`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex:85`),
  and an archived change has no draft status;
- it rewrites nothing under `openspec/` outside the change's own directory
  (`renumber.ex:102`), so the archive, the living spec and other changes'
  SCRs keep the old id;
- it replaces the id in whole files, so where the base also writes the id
  in a file the branch touched, the base's own mentions would move too.

The derived files (the archive index and the obligation lock) were edited
as text, although each has a writer
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_index.ex:100`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/obligation_lock.ex:231`).

## What Changes

- **Renumber one id a branch added (`verification/FR-9106`).**
  `mix gatehouse.openspec.renumber --id OLD [--to NEW]` moves OLD, with its
  scenario ids, to NEW in every line the branch added since its merge base
  with the base branch, in any file: open and archived change directories,
  the living specs, SCRs, code, scripts and tests. NEW is reserved through
  `mix gatehouse.openspec.id_next` when not given, and claimed when given.
  The archive index and the obligation lock are then rewritten by their
  writers, not edited as text. The task refuses, writing nothing, when OLD
  is in no line the branch added, or when the base already holds the
  branch's holder of OLD (an archive or a spec heading on the base is a
  published id).
- **Nothing is left behind (`verification/FR-9107`).** After writing, the
  task reads every line the branch added once more and fails naming each
  `path:line` that still holds OLD as a whole id, and it fails when
  `mix gatehouse.openspec.ids` still finds OLD held twice.

## Overlap with other changes

- `claim-requirement-ids-when-a-change-is-drafted` (approved,
  `verification/FR-1381`, `FR-1382`): claims at drafting time prevent most
  collisions, and `renumber CHANGE` moves a draft's ids. This change is the
  fallback when a claim was skipped or raced, and it shares that task's
  collision, replace and reservation code; the `CHANGE` form is unchanged.
- `renumber-approved-ids-through-a-proposed-contract` (approved,
  `verification/FR-1111`, `FR-1112`): an approved or in-progress change
  still renumbers through a proposed contract. Its non-goal "renumbering
  archived changes" stays true for an archive the base holds; an archive
  only the branch holds is not yet published, and this change moves it.
- `count-a-planned-roadmap-number-as-taken` (draft, `verification/FR-1413`,
  `FR-1414`): change numbers, not requirement ids; no shared code.
- `recheck-ids-and-citations-when-a-branch-merges-into-trunk` (draft,
  `gates/FR-084`): its merge hook names the fix of a collision; this task
  is that fix for an archived holder.
- The merge-driver half of the 2026-11-30 idea needs no change: the
  archive index and the obligation lock already merge by row key
  (`.gitattributes:6-7`, `verification/FR-050`). A replay of the hand merge
  `bc71168d02` with the `bookkeeping` driver registered merged both files
  and left only `openspec/specs/platform/spec.md` in conflict (MEASURED
  2026-12-01, design Evidence). Clones that lack the driver are
  `register-every-merge-driver-in-train-and-loop-clones`, and the index
  row an archive forgot is `write-the-archive-index-where-a-change-is-archived`.

## Non-Goals

- Moving an id the base already published: an archive, a living spec
  heading or an approved contract on the base stays fixed.
- Choosing which side moves. The person or the orchestrator names OLD on
  the side to move; `Ids.collisions/1` stays the rule for drafts.
- A new merge driver for derived files (see Overlap).
- A commit. The task writes files; the author commits them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-9106` and `verification/FR-9107`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Renumber` gains an id mode
  beside `change/3`; `mix gatehouse.openspec.renumber` gains `--id` and
  `--to`; the orchestrator skill's `references/tools.md` row.
- Products on the `lagrange` schema (Axonn, Reelsberry, RESHER) get the
  same task.

## Metric

Hand renumberings of an unlanded archive: 1 on 2026-11-30 (`4e70c1aa60`,
22 files). Target 0 after task 1.1: a commit that renames an id across an
archive without the task's `is now` line counts as one.
