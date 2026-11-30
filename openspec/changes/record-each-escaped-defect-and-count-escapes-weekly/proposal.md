## Why

The owner asked on 2026-11-28 (translated): "we ship releases that often do not work as expected, with many errors, especially with permissions and access. Do our reviews not work? Are the tests poor? How do we avoid this, automate it?"

The question cannot be answered from the repositories. The escape analysis of the same day (rsescape-1128, design.md Evidence) found 11 escapes on RESHER's main in 21 days only by reading commit bodies by hand, and called 11 a lower bound:

- No record kind holds a defect. A change request is the only filed record, and its template offers the signatures `repeat-gap`, `ping-pong`, `contradiction` and `verify-exit-3` (line 14 of `packages/gatehouse_openspec/priv/openspec/templates/scr.md`). None of RESHER's 618 SCR files is a defect.
- A fix commit names nothing it fixes. Of RESHER's 1428 commits in the window, none carries a `Fixes:` or `Escape-of:` trailer. The commit-message hook skips trailer lines (lines 96 to 99 of `packages/gatehouse/priv/githooks/commit-msg`), and a task commit accepts only `Test-Rewrite:` and `Co-Authored-By:` (line 33 of `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`).
- The weekly report counts escaped defects only as a gate step that went red on the base, or a revert (lines 2 to 8 of `packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/defects.ex`, `verification/FR-1131`). RESHER's two cross-company write holes (`be9d666d`, `3f93ec3f`) turned no gate red and reverted nothing: they were found by a probe and fixed forward, so the report counts zero for them.
- The review benchmark of `review-each-diff` measures the reviewer against recorded defects (`docs/measurements/review/corpus.tsv`, 11 rows, all Lagrange and Axonn). No escape reaches it unless someone writes the row by hand.

So a rise in access escapes is invisible until the owner sees it in a release.

## What Changes

- **`verification/FR-1591`: a defect record.** A change request may have the signature `defect` and four fields: `Found at:` (staging, owner, production, test, gate, probe), `Introduced by:` (change and commit), `Stage missed:` (task fault, test, review, gate, none) and `Class:` (access, data, ui, integration, performance, test-infra, gate-tooling, other). The record goes in the `scr/` directory of the change that fixes it. `mix openspec.check` refuses a defect record with a field missing, a value outside its list, or an `Introduced by:` commit that does not resolve.
- **`verification/FR-1592`: a fix commit names the escape.** A commit that fixes behaviour an earlier commit put on the base carries `Escape-of: <sha>` and `Caught-by: <stage>`. The commit-message rule refuses one of the two without the other, a sha that is not an ancestor of the commit, and a stage outside the `Found at:` list. `mix gatehouse.openspec.task_commit` accepts both trailers.
- **`verification/FR-1593`: a weekly escape report by class and stage.** `mix gatehouse.metrics` gains an escapes table beside its defects table: each `Escape-of:` commit of the week, joined with its defect record, counted by class and by stage missed, with a four-week trend per class and a line naming each escape with no defect record. Each escape without a row in the review benchmark corpus is listed, so the corpus grows from real escapes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1591` to `FR-1593`. It widens the escaped defects of `verification/FR-1131` from gate reds and reverts to fixes that name their escape, and leaves the attribution of `verification/FR-1131` as it is.

## Non-Goals

- Finding escapes no one names. A fix with no `Escape-of:` stays uncounted; the report's data-quality line counts commits whose subject or `Change:` trailer suggests a fix without the trailer, as advice.
- Blocking a release on the count. The report exits 0 whatever it counts (`verification/FR-1130`).
- Back-filling history. The 11 RESHER escapes of rsescape-1128 are filed once by RESHER as defect records; the platform reads them like any other.

## Metric

- Escapes of RESHER's main that the weekly report names: 0 of 11 for 2026-11-07 to 2026-11-28 by fix and introducing commit (the report has no figure that joins the two; at most the gate reds among them are counted, by landing), target 11 of 11 once RESHER files them, and every later fix with `Escape-of:`. Falsified by a RESHER fix commit on main whose body names the commit it fixes and which carries no `Escape-of:` trailer after this change lands in RESHER's pin.

## Impact

- `gatehouse_openspec`: the defect signature and its fields in the SCR template and the openspec check; `TaskCommit` allows `Escape-of:` and `Caught-by:`; `Gatehouse.OpenSpec.Metrics` gains an escapes figure and table.
- `gatehouse`: the commit-message rule for the two trailers (`commit-msg`, beside `commit-msg-text`) and its refusal keys in `priv/refusal_fixes.tsv`.
- Products: a fix commit that names its escape is counted. A commit with only one of the two trailers is refused until it carries both.

## Consumers

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/defects.ex`: the weekly report of Lagrange and RESHER; RESHER's 11 escapes of 2026-11-07 to 2026-11-28 (4 access, 2 of them cross-company write holes) become countable by class, so the owner's question "are permissions getting better" has a number. RESHER changes 154 and 156 are judged by the access row falling.
- `packages/gatehouse/priv/githooks/commit-msg`: every commit of RESHER and Lagrange; agents writing a fix add two trailers.
- `docs/measurements/review/corpus.tsv`: the review benchmark gains RESHER escape rows to measure the access checklist of `check-access-in-every-review-and-task-record` against.

Cost: one SCR signature with four fields, two trailers and one hook rule, one report table.
Escape hatch: a fix without the trailers is accepted and only listed as advice; `Class: other` and `Stage missed: none` take an escape that fits no class or stage.
