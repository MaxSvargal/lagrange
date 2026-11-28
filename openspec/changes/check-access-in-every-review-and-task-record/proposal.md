## Why

The owner asked on 2026-11-28 (translated): "we ship releases that often do not work as expected, with many errors, especially with permissions and access. Do our reviews not work? Are the tests poor? How do we avoid this, automate it?"

The escape analysis of the same day (rsescape-1128, design.md Evidence) counted 11 defects that reached RESHER's main between 2026-11-07 and 2026-11-28 and were fixed later by another commit. Four are in the access class, and two are real cross-company write holes in product code (RESHER `be9d666d`, `3f93ec3f`). Each of them passed a review that was never asked to look at access:

- The loop reviewer's prompt (lines 40 to 49 of `packages/lagrange_loop/lib/lagrange/loop/finish.ex`) blocks only on "a scenario not met, behaviour nobody approved, a test that does not test what it names". Its system prompt (lines 18 to 23 of `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex`) asks only whether the work does what the proposal and specs approved.
- The `lagrange-reviewer` skill names tenant isolation only as an item to escalate (line 105 of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`), and its test rule asks only that a test can fail (lines 69 to 71 of the same file). Nothing asks for a refused actor, another tenant's row as a reference, a read without its argument, `authorize?: false` on the action under test, or the status of a cited SCR.
- The task record check asks that a ticked task has a `Fault-injection:` and a `Caught-by:` line (lines 240 to 255 of `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`), not what fault the line names. RESHER change 10's task 7.1 added `Department` with two company references; its Fault-injection line named a cycle check, two business rules and a permission swap, and no reference fault (RESHER archived tasks.md line 90). The reference hole shipped and was fixed three days later in `be9d666d`.
- The `mix gatehouse.review` report of `review-each-diff` (blast radius, affected tests, mutants, scope; `packages/gatehouse/lib/mix/tasks/gatehouse.review.ex`) exists, and the loop reviewer never sees it: the prompt holds only the change's paths and the diff.

The fifth escape this checklist targets, RESHER `dfdac909`, built a content policy from SCR-017 when SCR-004 had decided the question and SCR-017 was superseded: the reviewer had no rule to check a cited SCR's status.

## What Changes

- **`coding-loop/FR-1630`: an access checklist in every review, a missing item blocks.** The loop reviewer's prompt and the `lagrange-reviewer` skill carry five items, each judged for every subject the diff touches: a refused-actor test for each touched policy; another tenant's row refused as a reference for each touched relation of a tenant resource; a case without the argument for each optional argument a filter or policy reads; no `authorize?: false` and no operator or system actor on the action under test, in tests or in lib outside setup; and each cited SCR is `accepted`, not `proposed`, `rejected` or `superseded`. The runner computes the subjects from the diff and lists them in the prompt. The verdict answers each subject as `met`, `missing` or `n/a` with a reason, and the runner records a `missing` answer as a blocking finding, so a `pass` with a missing item is a `block`.
- **`coding-loop/FR-1631`: a task that touches access names an access fault.** The task record check of `mix gatehouse.openspec.task_commit` and of the loop's runner refuses a task commit whose staged diff touches a resource that declares policies or a tenant attribute, or a policy check module, unless the task's `Fault-injection:` lines name an access fault: a removed or loosened policy check, another tenant's row or actor, a missing or nil actor, a missing argument. The words that count are a default English list a product extends in `.gatehouse.exs`. A task marker `{no-access-fault: REASON}` exempts the task and puts the reason in the reviewer's prompt.
- **`coding-loop/FR-1632`: the review report goes into the reviewer's prompt.** Before the reviewer's turn, the runner runs the `review:` sources of `mix gatehouse.review` against the change's base and puts the report, cut at a byte bound, into the prompt. A report that fails or times out is named in the prompt with its exit and the review goes on; the reviewer still reads only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1630` to `FR-1632`.

## Non-Goals

- Deriving the access tests themselves. The `another_tenant_reference`, `without_argument` and `refused_role` examples are `verification/FR-1588` to `FR-1590` in `derive-a-products-tests-from-its-declarations`; this change makes a review and a task record ask for them, written or derived.
- Mutating Ash policies. That is the `:ash` preset of `run-mutation-testing-on-demand-and-weekly`; its `Mutants:` line reaches the reviewer through the report of `coding-loop/FR-1632` once that change lands.
- A source rule against `authorize?: false` in lib. That is the opt-in `skip_authorization` rule of `ship-more-ash-way-source-rules`. The checklist item judges the action under test, which a source rule cannot tell from setup.
- Changing who decides tenant isolation. An escalation item stays the person's (`lagrange-reviewer` section 3); the checklist makes a reviewer look for the defect before it escalates the decision.

## Metric

- Access escapes per 21 days on RESHER's main: 4 between 2026-11-07 and 2026-11-28 (rsescape-1128), target 0 over the 21 days after the runner and the skill carry the checklist. Read from the weekly escape report of `record-each-escaped-defect-and-count-escapes-weekly` once it lands, by hand from fix commits until then. Falsified by an access fix commit on RESHER's main whose introducing commit was reviewed with the checklist and has no `missing` answer for its subject.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Finish.prompt/3` gains the checklist, the subject list and the review report; `Lagrange.Loop.Reviewer` gains the `checklist` array in its schema; the runner's `review/3` turns a `missing` answer into a blocking finding and runs the review report before the turn.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.TaskCommit` gains the access-fault check beside `evidence/1`; the `lagrange-reviewer` skill gains the checklist in section 2, the access-fault rule in check 5, and `mix gatehouse.review` in its lane-mode checks.
- `gatehouse`: an `access_faults:` key under `tasks:` in the settings schema, with the default word list.
- Products: a task commit that touches a resource with policies and names no access fault is refused until its line names one or carries `{no-access-fault:}`. A review that answers `missing` blocks.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/finish.ex`: every loop review of RESHER and Lagrange; RESHER's access escapes `be9d666d`, `3f93ec3f`, `416594f5` and the SCR escape `dfdac909` are the cases each item names. RESHER change 154 task 5.3 and change 156 are the product's own fixes of the reference class, and the checklist asks every later change for the test they make possible.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`: every lane and loop task commit of RESHER (11 escapes in 21 days, 545 of 2076 Fault-injection lines naming an access fault) and of Lagrange.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`: the orchestrator's lane reviews of both products.

Cost: one prompt section and one schema field, one runner branch, one task-record rule with a word list, one report run per review (seconds; its sources already run in `mix gatehouse.review`).
Escape hatch: `{no-access-fault: REASON}` on a task; `n/a` with a reason on a checklist subject; `review: [sources: []]` in `.gatehouse.exs` leaves the report out.
