## Why

On 2026-11-19 the owner asked the steward or orchestrator to read specs
and approve on its own when there is no conflict; to keep the specs right
in meaning, overlaps, dependencies and correctness, so a problem is caught
in the spec before code; and to split a proposal so its independent part
lands now and the dependent part later. The owner's rule also holds: a
generic capability missing in Lagrange is built in Lagrange, and a product
keeps only its product part.

The checks exist one by one, at different times. An approval refuses an
unordered overlap with an open change (`verification/FR-1137`); citations
must resolve (`verification/FR-1018`); dependency edges must be backed
(`verification/FR-1294`), the graph unbroken (`verification/FR-1012`) and
chains under their ceilings (`verification/FR-1295`); a guard needs a
person (`verification/FR-1188`); related open work is listed by its words
(`verification/FR-1306`). Each is its own module, and an approval by a
rule only adds a trailer
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:291`).
Nothing puts the checks together into one verdict an approver can act on,
and three kinds of problem have no check at all:

- a delta copied from a living requirement that a later landing changed
  (a stale MODIFIED block);
- two requirements that say opposite things. Two are open in this tree:
  `testing/FR-1033` (the commit gate runs beside the agent,
  `openspec/specs/gates/spec.md:258`) against `testing/FR-1344` of
  `make-the-commit-the-gate` (the commit is the gate,
  `openspec/changes/archive/2026-11-27-make-the-commit-the-gate/specs/gates/spec.md:41`), and
  `deployment/FR-402` of `cancel-prepush-runs-on-a-passed-base` against
  `deployment/FR-408` of `keep-a-run-whose-base-moved`;
- a product draft that specifies a generic mechanism the platform should
  own.

Without one verdict the steward cannot approve on its own, and a draft
blocked in one requirement waits whole.

## What Changes

- **One graph check** (`verification/FR-1343`).
  `mix gatehouse.openspec.graph_check CHANGE [--json]` reports each finding
  with its kind, ids and whether it blocks: `overlap`, `stale_delta`,
  `dangling`, `dependency`, `guard`. It reuses the existing checks and adds
  the stale delta.
- **Contradictions** (`verification/FR-1344`). Candidate pairs come from
  shared commands, settings, events and outcomes, and from the related
  ranking. A model judges each pair once, `contradicts`, `consistent` or
  `unsure`, quoting each side; judgments are cached by text hash.
- **Placement** (`verification/FR-1345`). A product draft that names a
  platform module, task or setting, or edits a platform capability, gets a
  `generic` finding with an intake branch for that part. A platform draft
  that names a product gets a `product` finding.
- **Split** (`verification/FR-1346`). When findings block only some
  requirements, the check prints a split, and `--write-split` writes part A
  (free now) and part B (depends on A and the blockers), ids unchanged.
- **The steward approves clean drafts** (`coding-loop/FR-565`) under the
  policy entry `approve_clean`, never a `critical` one or one it wrote,
  with `Approval-Rule: graph-clean`, and approves part A of a split.
- **Each base move rechecks open changes** (`coding-loop/FR-566`). One
  digest entry per new blocking finding on an approved or in-progress
  change.

## Non-Goals

- Resolving a contradiction. The check names it; an SCR or a change edit
  resolves it.
- Approving a `critical` change or one that modifies a guard: those stay a
  person's (`verification/FR-1188`).
- Replacing `mix gatehouse.openspec.approve`'s own checks; the graph check
  runs before it.
- Moving a product draft's generic part into Lagrange: the intake branch
  (`take-product-proposals-through-intake-branches`) does that.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1343` to `verification/FR-1346` (added).
- `coding-loop`: `coding-loop/FR-565`, `coding-loop/FR-566` (added).

## Metric

- Drafts approved without a person per week, and the share of them later
  reverted or given an SCR within 14 days. Baseline: the drafts of the 14
  days before task 3.1 lands, counted by task 4.1, `MEASURED <date>`.
  Target: more than half of drafts approved by the rule, under 5% of them
  reverted, falsified by a revert rate over 10% in any 14 days.
- Contradictions found among open changes at task 4.1: the two named in
  Why are the known floor.

## Impact

- `gatehouse_openspec`: a new `Gatehouse.OpenSpec.GraphCheck` and the task
  `mix gatehouse.openspec.graph_check`, reusing `Gatehouse.OpenSpec.Citations`,
  `Gatehouse.OpenSpec.DependencyMet`, `Gatehouse.OpenSpec.Chains`,
  `Gatehouse.OpenSpec.Guards`, `Gatehouse.OpenSpec.Related` and the overlap
  finder of `verification/FR-1137`.
- `lagrange_loop`: `Lagrange.Loop.Steward` (the `approve_clean` entry, the
  sweep on a base move), through `Gatehouse.OpenSpec.Approve` with a rule.
- Depends on `give-each-capability-an-owner` (`verification/FR-1137`),
  `answer-forward-questions-before-approval` (`verification/FR-1306`) and
  `steward-the-loop-host-by-a-written-policy` (`coding-loop/FR-365` to
  `FR-368`).
