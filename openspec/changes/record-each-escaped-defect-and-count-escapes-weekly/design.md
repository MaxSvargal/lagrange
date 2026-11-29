## Context

`mix gatehouse.metrics` prints the weekly cost, speed and quality report (`verification/FR-1130` to `FR-1134`). Its defects table reads the gate step events and the reverts on the base (`Gatehouse.OpenSpec.Metrics.Defects`). A defect that no gate catches and no revert undoes, which is what an owner sees in a release, leaves no event: the fix is an ordinary commit, and the only filed record kind, a change request, has no defect signature. The review benchmark (`mix gatehouse.review.benchmark`) measures review sources against a hand-written corpus of defect commits.

## Evidence

Read 2026-11-28 on Lagrange `origin/main` `7df7cf1c9` and RESHER `origin/main` `f334af30` (escape analysis rsescape-1128):

- Line 14 of `packages/gatehouse_openspec/priv/openspec/templates/scr.md`: `Signature: repeat-gap | ping-pong | contradiction | verify-exit-3`; no defect kind and no fields for where a defect was found or what introduced it.
- Lines 96 to 99 of `packages/gatehouse/priv/githooks/commit-msg`: the body-width check skips trailer lines; no line of the hook reads a trailer's key or value.
- Line 33 of `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`: `@trailers ~w(Test-Rewrite Co-Authored-By)`, the only trailers a task commit takes.
- Lines 2 to 8 of `packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/defects.ex`: an escaped defect is a gate step red after green on the base, or a revert of a landing.
- `docs/measurements/review/corpus.tsv`: 11 rows (`kind commit file lines what`), all Lagrange and Axonn commits.
- RESHER, counted in rsescape-1128: 618 SCR files, none of kind defect (their kinds are contradiction, contract not checked, design mismatch, repeated gap and similar); 1428 commits from 2026-11-07 to 2026-11-28, none with a `Fixes:` or `Escape-of:` trailer; no staging or acceptance red record under `docs/`.
- The 11 escapes found by hand, each a fix with its introducing commit (rsescape-1128 table): resher@be9d666d9bb1668006dc87638d16763e5aba43fb (introduced by `aebdf05d`, access), resher@3f93ec3f6a1b0f4443550003508636908e80b3f1 (wave 0 and changes 08 to 11, access), resher@3e9f44fa (`55263b71`, access, auth time bomb), resher@416594f5233529b966eb5211e4a222b3808ee135 (`13f7d9e0`, `3eb4a5fe`, access), resher@fba80d96 (`2d00e558`, data), resher@2535517e (`3f93ec3f`, performance), resher@677eb176 (`2d00e558`, test infra), resher@4f15076c (`16c67f4c`, test infra), resher@350fbb3c (`f82a9f74`, test infra), resher@d25668fb (`4a1b40b0`, gate tooling), resher@dfdac90915ef00b51b128f4cfd9e845179e30221 (`c33a40c8`, process: a superseded SCR built).

## Goals / Non-Goals

Goals: every fix of an escape can name the escape in two trailers, a filed defect record classifies it, and the weekly report counts escapes by class and stage missed, with a trend. Non-Goals: detecting unnamed escapes; blocking on a count; back-filling.

## Decisions

### D1. A defect is a change request with signature `defect` (`verification/FR-1591`)

The SCR template gains `defect` in its `Signature:` list and a `## Defect` block with four lines: `Found at:`, `Introduced by: <change> <sha>`, `Stage missed:` and `Class:`. The lists are closed: found at `staging | owner | production | test | gate | probe`; stage missed `task-fault | test | review | gate | none`; class `access | data | ui | integration | performance | test-infra | gate-tooling | other`. The record sits in the `scr/` directory of the change named by the fix commit's `Change:` trailer, so no new directory and no new reader is needed; `Status:` is `accepted` once the fix lands. The openspec check reads the block and refuses a missing line, a value outside its list, or a sha `git rev-parse --verify SHA^{commit}` cannot resolve.

Alternative: a new `openspec/defects/` directory. Rejected: the SCR reader, its ids and its status lines already exist, and a defect is fixed by a change.

### D2. Two trailers on the fix (`verification/FR-1592`)

`Escape-of: <sha>` names the commit that introduced the escape; `Caught-by: <found-at>` names where it was found, from the list of D1. A new hook script `commit-msg-escape`, called by `commit-msg` beside `commit-msg-text`, refuses: one trailer without the other; a value that is not 7 to 40 hex characters; a sha that `git merge-base --is-ancestor SHA HEAD` rejects; a `Caught-by:` value outside the list. Each refusal is a key in `priv/refusal_fixes.tsv` with its fix line (`verification/FR-1102`). `TaskCommit`'s trailer list gains both keys. A task's `Caught-by:` line in `tasks.md` names a test and is unrelated; the trailer is only read on a commit that also has `Escape-of:`.

### D3. The escapes table (`verification/FR-1593`)

`Gatehouse.OpenSpec.Metrics` gains `Escapes`, read from `git log --format=%H%x00%(trailers)` over the window on the base's first-parent chain. Each `Escape-of:` commit is joined to the defect record whose `Introduced by:` names the same sha (prefix match on the shorter one), giving its class and stage; one with no record is counted under `unclassified` and named on a data-quality line. The table prints counts by class and by stage missed, a four-week trend per class from the same history the report already keeps, and each escape whose fix commit has no row in the review corpus. `--json` carries the same figures. The defects table of `verification/FR-1131` is unchanged; a fix that also turned a gate red is counted in both, and the table says so.

## Risks / Trade-offs

- [Agents forget the trailers.] The data-quality line counts fix-like commits without them; the `lagrange-reviewer` skill can ask for them once `check-access-in-every-review-and-task-record` lands.
- [A wrong `Escape-of:` sha.] The ancestor check refuses a sha off the base; a wrong but real sha is a judgement the review catches.
- [Class drift.] The closed list keeps the table comparable across weeks; `other` takes the rest.

## Migration Plan

1. Land the SCR signature and its check.
2. Land the hook rule and the task-commit trailers.
3. Land the escapes table. RESHER then files its 11 escapes once as defect records.

Rollback: each step is additive; the table reads nothing when no commit has the trailer.
