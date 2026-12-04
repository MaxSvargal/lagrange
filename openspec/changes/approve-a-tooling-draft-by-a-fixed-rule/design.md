## Context

A steward pass reads the policy, takes the repository's stream rows as
triggers (`packages/lagrange_loop/lib/lagrange/loop/steward.ex:123`), and
for each entry a row matches runs the deny list, the author check and the
action's precondition before the verb
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex:150-161`). The
`approve` precondition only asks for a `change` field
(`steward.ex:263`), and the verb calls `Gatehouse.OpenSpec.Approve.approve/3`
`by: :orchestrator` with `Acted-By: steward`
(`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:55`).
`Approve` with `check: true` decides the same way and writes nothing
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:68`); its
refusals already cover the status check, strict validation, the contract
and the escalation reasons
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex:28`).

## Goals / Non-Goals

**Goals:** a tooling or process draft that passes four fixed tests is
approved with no model and no orchestrator turn; any other draft reaches
the orchestrator once, with the test that failed and why.

**Non-Goals:** a new approval path beside `Approve`; a model judge.

## Decisions

- **D1. Drafts are synthetic rows of the pass, not stream rows.** The pass
  loads the tree once (`Gatehouse.OpenSpec.Tree.load/2`) and adds, for
  each open change whose `status` is `draft`, the row `%{"row" => "draft",
  "repo" => repo, "change" => id, "id" => "draft:ID:HASH"}`, HASH being a
  hash of the change directory's file names and contents. The row is not
  written to the stream. *Alternative:* the drafting session appends a
  stream row. Rejected: a draft written by a person or pulled from a lane
  has no such writer, and a stream row would outlive an edit of the draft.
- **D2. The rule is the `approve` precondition for a `draft` row.** The
  tests run in `check(%{action: :approve}, ...)`, in this order, cheapest
  first, and stop at the first failure:
  1. `level`: the change's `.openspec.yaml` `level` is `process`.
  2. `check`: `Approve.approve(root, [id], by: :orchestrator, check: true)`
     returns the change under `approved:`; otherwise the reason is the
     joined `refused:` text.
  3. `questions`: the body of `## Open Questions` in `design.md`, and of
     `## Open Questions` in `proposal.md` when present, is absent, empty,
     or begins with the word `None` followed by `.` and nothing else on
     that paragraph. "None blocking. Noted for the person:" fails: it
     carries a note for a person.
  4. `duplicate`: `GraphCheck.run/3` holds no `overlap` finding, and no
     other open change scores at or above `duplicate_ratio` (the entry's
     limit, default 0.6) times the draft's own score, both scored by
     `Gatehouse.OpenSpec.Related` with the draft's own text as the query.
  The deny list (`coding-loop/FR-368`) and the author check
  (`coding-loop/FR-366`) run before, as for every action.
- **D3. A failed test is an escalation, not an error.** It returns
  `{:escalate, "approve rule", text}`, so the digest
  (`Lagrange.Loop.Steward.Digest`) holds one entry keyed by the row id with
  options `approve`, `send back` and `close`, and the state records the
  key as done; the same unedited draft is not escalated again. A refusal
  of the verb itself after the checks passed stays an error, as today.
- **D4. Self-normalised duplicate score.** `Related.rank/3` prints lines;
  `Related` gains `score/3`, the same `tf * log(N / df) / sqrt(length)` as
  a number per entry id, so the draft's score against itself is the
  denominator. The ratio makes the threshold independent of the draft's
  length. The default 0.6 is a start value; task 3.1 measures it on the
  open changes.
- **D5. The approval names the rule.** The verb passes the trailer
  `Approval-Rule: tooling-draft` beside `Acted-By: steward`.

## Risks / Trade-offs

- [A real duplicate scores under the ratio] -> it is approved; the
  orchestrator's batch review and the graph check's `overlap` on landing
  still see it. Task 3.1 sets the ratio from the known duplicate pairs.
- [A distinct change scores over it] -> it goes to the orchestrator with
  the other change named; one turn, as today.
- [`Approve` in check mode drifts from the real call] -> both are one
  function with one flag; the verb's own refusal stays an error.

## Migration Plan

No data change. Add an entry `[id: "approve-tooling", action: :approve,
repo: "lagrange", trigger: [row: "draft"]]` to the host's policy after
task 3.1, first under a shadow pass (`coding-loop/FR-497`). Rollback:
remove the entry.

## Open Questions

None.

## Reuse record

- `Gatehouse.OpenSpec.Approve` with `check: true`: the `approve --check`
  test, unchanged.
- `Gatehouse.OpenSpec.GraphCheck`: its `overlap` finding.
- `Gatehouse.OpenSpec.Related`: the term score, exposed as a number.
- `Gatehouse.OpenSpec.Tree` and `Metadata`: the open drafts and their level.
- `Lagrange.Loop.Steward.Deny`, `Authorship`, `Digest`, `Budget`, `Shadow`:
  unchanged, called as for every action.
- Considered and not used: `approve-small-work-by-a-standing-rule`
  (deferred; it covers maintenance drafts without specs and a rule table in
  `.gatehouse.exs`), and the graph-clean entry of `coding-loop/FR-565`
  (needs the model judge of `verification/FR-1344`).

## Forward review

### Related changes

- `steward-the-loop-host-by-a-written-policy`: required; the action, the
  deny list and the digest.
- `check-a-draft-against-the-spec-graph-before-approval`: `approve_clean`
  approves any clean draft with a model's contradiction check; this rule
  is narrower (process only) and model-free. Both may be listed; a draft
  approved by one is no longer a draft for the other.
- `approve-small-work-by-a-standing-rule`: deferred; untouched.

### Options

Two-way door: a policy entry and a precondition; removing the entry stops
it.

| Option | Cost now | Risk | Choice |
|---|---|---|---|
| A. Four fixed tests in the runner, drafts as pass rows | one precondition, one row source | duplicate score misses | A |
| B. Wait for `approve_clean` | none | needs the model judge; platform drafts included | |
| C. A `draft` stream row written at drafting | a writer per drafting path | drafts from people or lanes never appear | |

Switch if: more than one approval in 20 by this rule is reverted.

### Load and time budget

One tree load per pass, one `Approve` check, one graph check and one
score per unconsidered draft; seconds each, to be `MEASURED` by task 3.1.

### Complexity

O(D x C) for the score, D unconsidered drafts and C open changes.

### Resource bounds

The pass keeps one done key per row id in the existing state file.

### Recursion and re-entry

An approval turns the draft `approved`, so the next pass yields no row for
it.

### Failure and degraded mode

A tree that does not load or a check that raises is an escalation naming
the test, never an approval.

### Security and tenancy

The deny list runs first and is unchanged; only `process` drafts pass.

### Public interface

New: the pass row `draft`, the entry limit `duplicate_ratio`, the trailer
value `tooling-draft`, `Gatehouse.OpenSpec.Related.score/3`.

### Observability

Audit rows of each approval, digest entries of each failed test, and the
`Approval-Rule` trailer in `git log`.

### Second and third step

The same row source can feed an `archive` action on drafts whose tasks
are all ticked.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/steward.ex:123`,
`packages/lagrange_loop/lib/lagrange/loop/steward.ex:263`,
`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:55`,
`packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex:50`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:68`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check.ex:140`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/related.ex:15`.
