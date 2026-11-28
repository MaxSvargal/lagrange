## Why

Two kinds of loop asks were answered by hand in bulk on 2026-11-28, each with the same text for every run:

- **A commit the hook refused because the branch was behind the base.** A loop run whose commit the repository's hook refuses parks with the hook's reason and the checked tree kept (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2549`, `coding-loop/FR-606`). When the refusal comes from the base (a rule or ceiling main has since fixed, a red verdict that main has since cleared), the answer is always "merge main, commit again". At 08:22Z the orchestrator sent that answer to 16 Lagrange runs by hand. Approved `answer-the-loops-repeated-asks-by-rule` (`coding-loop/FR-364`) answers base conflicts by rule (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1156`), not hook refusals.
- **An answer addressed by the loop id.** At 09:20Z a batch of 52 answers was first sent by loop id and every one failed with "no run X" (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:193`), then was sent again by run id. The orchestrator knows loops by their id in `status`; the answer needs the run.

## Evidence

- decisions-tail.tsv: `2026-11-28T08:22Z answers 16 hook-refused Lagrange loop runs` ("merge main, commit again"), `2026-11-28T09:20Z answers: 52 waiting Lagrange runs` ("first pass used loop ids (no run X), resent by run id"); 30 lines in all name an answer batch or an ask kind.
- Input lg-answers-1.sh: one answer text sent to 8 runs and another to 3, by a loop of `mix lagrange.loop answer RUN TEXT --by orchestrator`.

## What Changes

- **`coding-loop/FR-1627`: a hook-refused commit of a run behind its base is merged and committed again by rule.** When the hook refuses a run's commit and the run's base has moved since the run started, the runner merges the new base into the kept tree's worktree with the repository's merge drivers, runs the commit through the hook once more, and on success records the rule answer `base_merged_commit` with an audit row and resumes the run. A merge with conflicts, or a second refusal, parks the run with the ask as today, naming both refusals. A run whose base has not moved is parked as today.
- **`coding-loop/FR-1628`: `answer` and `decide` take a loop id or a change name for its one waiting run.** When the id given to `mix lagrange.loop answer ID TEXT` (or `decide`) names no run but names a loop or a change with exactly one waiting run, the answer goes to that run and the output names it; with several waiting runs it refuses and lists their run ids; with none it says so naming the loop or change.

## Non-Goals

- Answering a hook refusal whose cause is in the run's own diff: that is the coder's to fix, through the ask.
- Base conflicts and their resolver session: approved `coding-loop/FR-364` and `coding-loop/FR-765`.
- Stale asks of finished or withdrawn runs: approved `close-every-ask-its-run-can-no-longer-take` (`coding-loop/FR-736` to `FR-740`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1627` and `coding-loop/FR-1628`.

## Metric

- `rule_shaped_answers_sent_by_hand`: answers with one text sent to many runs: 16 plus 52 on 2026-11-28 (two batches of the input). Target 0 for these two kinds.

## Impact

- Package `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (the refused-commit path), `packages/lagrange_loop/lib/lagrange/loop/decide.ex` (target lookup), tests in `packages/lagrange_loop/test/lagrange/loop/refused_commit_rule_test.exs` and `packages/lagrange_loop/test/lagrange/loop/answer_by_loop_test.exs`.

## Consumers

- The Lagrange and RESHER loops on 130: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` parks every hook-refused commit today; behind-base ones resume without an answer.
- The orchestrator and the steward: `mix lagrange.loop answer` accepts the id `status` prints.
- Approved `answer-the-loops-repeated-asks-by-rule`: its audit rows gain one rule kind.

Cost: about 2 tasks in `lagrange_loop`; one extra hook run per refused commit of a run behind its base.
Escape hatch: `loop: [refused_commit_rule: false]` parks every refusal as today; an answer by run id works as before.
