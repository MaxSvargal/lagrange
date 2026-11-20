## Why

The orchestrator approves tooling and process drafts by hand, in batches,
under the owner's standing permission. Each approval is the same four
checks: `approve --check` is green, the draft holds no open question, it
touches no product, money, stock, tenant or security area, and no open
change already does the same work. None of the four needs a model, yet
each costs an orchestrator turn.

The steward has an `approve` action (`coding-loop/FR-365`), but nothing
reaches it and it checks almost nothing:

- No stream row names a draft. The steward's triggers are the repository's
  verdict stream rows (`packages/lagrange_loop/lib/lagrange/loop/steward.ex:123`),
  and the rows written today are `verdict`, `classified`, `ask`, `closed`,
  `rule_answer` and `steward`. A policy entry for `:approve` has no row to
  match.
- Its precondition is only that the row names a change
  (`packages/lagrange_loop/lib/lagrange/loop/steward.ex:263`). The deny list
  (`packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex:50`) refuses a
  `product` level, a `critical` radius, a foreign app and the sensitive
  words, so a `level: platform` draft passes it.
- A refusal by `Gatehouse.OpenSpec.Approve` comes back as an action error
  (`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:68`),
  which the pass retries until the thrash stop, so the orchestrator hears
  "stopped" instead of the reason.
- Nothing reads a draft's open questions, and nothing compares a new draft
  with the open changes. The graph check's `overlap`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check.ex:140`)
  fires only when two changes edit the same requirement id, and a
  duplicate draft adds new ids.

`check-a-draft-against-the-spec-graph-before-approval` (`coding-loop/FR-565`)
approves a draft the graph check finds clean, which includes a model's
contradiction judgment. This change is the model-free rule beside it.

## What Changes

- **Each open draft is a trigger (`coding-loop/FR-593`).** Each steward
  pass adds one `draft` row per open change of status `draft` in the
  repository, keyed by the change and a hash of its files, so a policy
  entry `trigger: [row: "draft"]` matches it, an edited draft is a new
  row, and an unedited one is considered once.
- **A fixed rule of four tests decides (`coding-loop/FR-594`).** Before
  the `approve` verb runs on a `draft` row, the runner checks, in order:
  the draft is `level: process`; `Approve.approve(..., check: true)` holds
  it approvable; `design.md` and `proposal.md` hold no open question; and
  no other open change is a duplicate (a graph `overlap`, or a term score
  against another open change at or above the entry's `duplicate_ratio`
  of the draft's own score, default 0.6). All four hold: the steward
  approves with `Approval-Rule: tooling-draft`. The first that fails is
  escalated once per row to the digest, which wakes the orchestrator,
  naming the test, the reason and the change it duplicates.

## Non-Goals

- Approving a `platform`, `structure` or `product` draft by rule. They stay
  the orchestrator's or the person's.
- Judging contradictions or placement; that is `coding-loop/FR-565`.
- Changing the deny list of `coding-loop/FR-368`; this rule runs after it.
- Approving the steward's own drafts; `coding-loop/FR-366` still refuses
  them before the rule.
- Answering an open question. A draft with one goes to the orchestrator.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: `coding-loop/FR-593` and `coding-loop/FR-594` (added).

## Metric

- Tooling and process drafts approved by an orchestrator turn, per week:
  no baseline; task 3.1 counts the last 14 days from `Approved-By` and
  `Acted-By` trailers. Target: every draft that passes the four tests is
  approved by the steward.
- Approvals by this rule later reverted or reopened, per 20: target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Steward` (the `draft` rows, the check of
  the `approve` action), `Lagrange.Loop.Steward.HostActions` (the trailer),
  `Lagrange.Loop.Steward.Policy` (the entry's `duplicate_ratio` limit), and
  the example policy `priv/steward.example.exs`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Approve` (`check: true`),
  `Gatehouse.OpenSpec.GraphCheck` and `Gatehouse.OpenSpec.Related` are
  called, not changed, apart from a scoring function `Related` exposes.
