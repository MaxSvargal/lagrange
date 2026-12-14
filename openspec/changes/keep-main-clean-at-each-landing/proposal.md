**Status:** approved; `verification/FR-1124` withdrawn 2026-12-14 by owner rule (`never-hold-development-on-anything-but-precommit`).

## Why

Two kinds of leftovers pile up on `main` and around it, and every lane
pays for them.

- **Standing warnings drown new ones.** A full run on `main` warns,
  whatever the diff: `openspec/specs/testing/spec.md` at 160060 bytes
  over its row of 160000, `docs/agents/codemap.md` at 5342 over 5165 and
  `docs/agents/measurements.md` at 3852 over 3326 (MEASURED 2026-11-06,
  `wc -c` against the `bytes.ceiling` rows), and the `prompt_names`,
  `complexity` and `rule_tests` steps. Every lane report repeats them,
  and a warning a lane adds reads like one more line of the same list.
  `budget-the-ratchets-with-headroom` (`verification/FR-1092`) stops a
  lane's `precommit` from printing a limit its diff did not touch, and
  `pay-down-the-warnings-main-carries` (on `lane/debt-specs`) pays the
  complexity and rule-test counts. Neither stops a landing from adding a
  warning, and nothing gives a standing warning an owner and an end.
- **Landed lanes stay.** The repository holds 119 `lane/*` branches, 86
  of them already in `main`, and 27 worktrees (MEASURED 2026-11-06, `git
  for-each-ref`, `git merge-base --is-ancestor`, `git worktree list`).
  `mix gatehouse.lanes.prune` (`testing/FR-1060`) removes a landed lane's
  worktree and then its branch, but only for a branch with a worktree; a
  merged branch whose worktree was removed by hand stays forever. The
  lander of `land-every-lane-through-one-queue` (on
  `lane/agent-throughput`) removes the one lane it landed. Of the 33
  unlanded lanes, 5 are older than a day and one is 6 days old, and no
  report puts them in front of a person.

## What Changes

- **A register of known warnings (`verification/FR-1123`).**
  `ops/baselines/warnings.tsv` holds one row per warning a full run on
  the base prints: the step, a stable key, the owning change and an
  expiry date. A row's owner is an open change, and a row added or
  extended expires at most 60 days after the day it is written.
- **Withdrawn 2026-12-14 by owner rule** (`never-hold-development-on-anything-but-precommit`, `coding-loop/FR-10026`): only precommit refuses a landing, so `verification/FR-1124` is withdrawn and its tasks 4.1 and 4.2 are not built as refusals: a new warning is a line of the hand-back report and a fix item for its owner, never a returned entry or a failed verdict, and it is folded by the register (`verification/FR-1123`, `FR-1125`, `FR-1126`); the sweep and the stale-lane reports stay.
- **A landing refuses a new warning (`verification/FR-1124`).** The
  landing's full run on the merged tree compares its warnings with the
  register; a warning with no row returns the entry with the step, the
  key and the fix. The hand-back's trial merge reports the same.
- **An expired row is an error (`verification/FR-1125`).** A row past
  its expiry, a row whose owner is archived or missing, and a row no
  warning matches each fail the gate that reads the register. A row
  ending within the person queue's window is a `deadline` item.
- **Known warnings fold to one line (`verification/FR-1126`).** A gate
  run prints registered warnings as one count with the next expiry, and
  prints each unregistered warning in full, so a new warning is the only
  warning a lane report shows.
- **The landing sweeps landed lanes (`coding-loop/FR-158`).** After each
  entry, landed or returned, the lander removes every landed, clean lane
  worktree by `testing/FR-1060` and deletes every landed lane branch no
  worktree holds, with `git branch -d` only. `mix gatehouse.lanes.sweep`
  runs the same on request.
- **Stale lanes are reported by age (`coding-loop/FR-159`).** The sweep
  ends with the unlanded lanes older than three days, oldest first, with
  their age, drift, worktree state and the changes only they hold.
- **An abandoned lane is one person item (`coding-loop/FR-160`).** An
  unlanded lane older than seven days is a `stale-lane` item in `mix
  gatehouse.needs_person`, recommending a hand-back when it merges
  cleanly and a person's delete when it does not.

## Non-Goals

- Paying today's warnings. `pay-down-the-warnings-main-carries` and the
  splits of the testing spec do that; this change gives each an owner
  and a date until they do.
- Deleting unlanded work. No command of this change deletes a branch
  the base does not hold or a worktree with uncommitted files; only a
  person does, by the command the item prints.
- Changing how a limit row is judged (`verification/FR-1090` to
  `FR-1094`) or the debt rows of `testing/FR-929`.
- Remote branches. The sweep reads and deletes local refs only.

## Metric

- Standing warnings a lane report repeats: 6 kinds on 2026-11-06;
  target 0 printed in full, each folded into the known count.
- Warnings added by a landing: not counted today; target 0, refused.
- Landed lane branches standing: 86 of 119 on 2026-11-06; target 0
  after each landing.
- Unlanded lanes older than 7 days with no person item: 0 of 33 on
  2026-11-06 (none older than 6 days); target 0.

## Risks and open questions

- **Q1. Where does the register live, and who may add a row?**
  Recommended: `ops/baselines/warnings.tsv`, beside the other baselines,
  writable by agents; the check holds each row to an open owner change
  and a 60-day expiry, so a row is a dated promise, not a silence. The
  alternative, a protected path, would turn every honest row into a
  person item.
- **Q2. What is a warning's key?** A step prints prose. Recommended: the
  step name and the first path or row key the line names, else the line
  with every digit run replaced by `N`, so a count that moves keeps its
  key and a new file gets a new one.
- **Q3. Seed rows for today's warnings: whose change owns each?**
  Recommended: `pay-down-the-warnings-main-carries` for `complexity` and
  `rule_tests`; `split-the-gates-out-of-the-testing-capability` for the
  testing spec; `budget-the-ratchets-with-headroom` for the two docs;
  `validate-the-platforms-prompts` for `prompt_names`. Each expires
  2026-12-31 unless its owner sets an earlier date.
- **Q4. Stale and abandoned thresholds.** Recommended: 3 days to report,
  7 days to ask the person, both settable under `lanes:`. Today's lanes
  land within a day or are forgotten, so three days separates the two.
- **Q5. Should the sweep also delete `loop/*` branches?** Recommended:
  yes, the same patterns as `lanes: [branches:]` of
  `queue-every-persons-decision-in-one-place`, since the loop runner's
  branches land the same way.
- Risk: a landing that sweeps a lane another orchestrator is about to
  reuse. Mitigation: only branches the base holds go, and `testing/FR-1060`
  keeps a lane cut from the base with no work of its own.
- Risk: the lander and the drift report of `see-the-unlanded-lanes`
  read the same refs twice. Mitigation: the sweep's stale section calls
  `Gatehouse.Branches` once it lands; until then it reads refs itself.
- Risk: `land-every-lane-through-one-queue`, `see-the-unlanded-lanes`
  and `pay-down-the-warnings-main-carries` live on lanes and cannot be
  in `depends_on` yet; each is added when it reaches this tree.
- Risk found while drafting: `see-the-unlanded-lanes` declares
  `testing/FR-1023` and `FR-1026` to `FR-1029`, which `main` already
  holds (`stop-a-push-that-breaks-a-product` holds `FR-1026` and
  `FR-1027`). This change cites that draft by name, not by id; its trial
  merge renumbers it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1123` to `verification/FR-1126`.
- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-158` to `coding-loop/FR-160`.

## Impact

- `packages/gatehouse`: `Gatehouse.Warnings` (register, keys, the
  `warnings` step, the fold in `Gatehouse.Report`), `Gatehouse.Lanes.Sweep`
  and `mix gatehouse.lanes.sweep` over `Gatehouse.Lanes.Prune`.
- `packages/gatehouse_openspec`: the lander's sweep call and the landing
  comparison (`Gatehouse.OpenSpec.Land`, from
  `land-every-lane-through-one-queue`), `stale-lane` items in
  `Gatehouse.OpenSpec.PersonQueue`.
- `ops/baselines/warnings.tsv` (new) and `ops/lib/gates.ex` (the step).
- Skills: `lagrange-reviewer/references/landing.md` and the orchestrator's
  `references/lanes.md` name the sweep instead of the one-lane removal.
