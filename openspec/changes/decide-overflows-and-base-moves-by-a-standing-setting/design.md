## Context

`Lagrange.Loop.Runner.overflowed/7` ends an overflowed task in one of
four outcomes: `blocked`, `continue`, `choose` and `split`. `choose`
comes when the note carries no integer `rest_tokens`, when the rest fits
but the kept tree holds more blocking findings than `repairs`, and when
`continue` is exhausted; it parks with the ask "choose continue, split or
rewrite". `split` parks with "overflow: split the rest of task ID around
what is done". In both, a person reads the partial note and almost
always splits.

The subtask machinery exists: `add_subtask/4` writes a ticked
`ID.n Stable part:` line under the task (`coding-loop/FR-234`), and
`Lagrange.Loop.PlanCheck` refuses a task without a Verify step or with an
estimate above `task_share` of `session_tokens` (55000 at the defaults).

Before a task's turn `coding-loop/FR-253` merges a moved base; on a
conflict `Lagrange.Loop.BaseRule.attempt/4` (`coding-loop/FR-364`)
answers paths that have a merge driver or are lock files, and writes the
audit row `AskStream.rule_answered/4`. Any other conflict parks. An
answer's turn already resolves a conflicted merge, with its failure
checks (`coding-loop/FR-382`).

`Lagrange.Loop.Config` holds no setting naming decisions the owner
leaves to the loop. The steward draft (`steward-the-loop-host-by-a-written-policy`,
D2) lets a model choose among continue, split and rewrite under a host
policy file; it is approved and not landed.

## Goals / Non-Goals

**Goals:**

- Under a setting the person writes once, an overflow is split and a
  base conflict is merged by the loop, with no ask.
- Every such decision is recorded beside the rule answers.
- A failed attempt costs one turn and leaves today's ask with the
  attempt named.

**Non-Goals:** see proposal.md.

## Decisions

### D1. One setting in the product's settings, default off

```elixir
loop: [
  standing: [
    overflow: :split,      # or :ask (default)
    base_moved: :merge,    # or :ask (default)
    reserve: [:critical],  # blast radii that keep every ask
    split_depth: 2
  ]
]
```

The setting lives in `.gatehouse.exs`, which agents cannot edit, so
only a person widens the loop's autonomy. `Config` refuses an unknown
key or value, naming it. The `autonomy:` field of `.openspec.yaml` is not
read: it labels how a change was written, not what the loop may decide.

Considered: a host-profile key. Not adopted: the decisions concern the
product's work, and a product with two hosts should decide the same on
both.

### D2. The split is a planner turn checked by the plan check

On `split` or `choose` under `overflow: :split`, the runner runs one
planner turn on the kept tree (the kept diff restored, the partial notes
and the task text in its prompt) whose only allowed edit is new lines
under the task in `tasks.md`. The runner then reads the diff: any other
path, a line that is not a new open subtask, or a `PlanCheck` finding
refuses the split, resets `tasks.md` and parks with the ask of
`coding-loop/FR-243` plus `split by standing setting failed: <first
finding>`. A valid split is committed as the runner, its estimate is the
sum of the subtasks' `{tokens:}`, and the subtasks run in order; the
first gets the kept diff. The parent is ticked when its last subtask
closes, as a task with ticked stable parts is today.

Considered: the steward's model choosing continue, split or rewrite. Not
adopted for this setting: the owner's standing choice is split, and the
steward stays for other asks.

### D3. Depth limit

A subtask's depth is the number of id levels below the task the loop
first split. An overflow at `split_depth` keeps the ask, so a task the
planner cannot size stops after at most two splits.

### D4. The merge turn reuses the answer's conflict path

Under `base_moved: :merge`, after `BaseRule.attempt/4` declines, the
runner leaves the merge in progress and runs a coder turn with the
prompt `coding-loop/FR-382` gives an answer's turn, without an answer.
It then applies FR-382's failure checks (merge in progress, base not in
the branch, a marker in a conflicted path) and runs the product's commit
gate (`mix precommit` here) on the merged tree. Any failure resets the
branch and parks with the FR-253 ask plus `merge by standing setting
failed: <first finding>`. The attempt is keyed by change and base
commit in the run's events, so a later loop on the same base parks at
once.

### D5. What stays for a person

The `reserve` radii keep every ask of their changes. A conflict on
`openspec/specs/**`, any `contract.yaml`, a person file
(`verification/FR-1118`) or a path the product's readonly lint names
parks with no turn, since an agent may not edit it. The setting never
touches a change request, a test rewrite, a `{person:}` task, a contract
dispute or a note's `blocked` ask.

### D6. Audit

Each decision appends one `standing_decided` row through
`Lagrange.Loop.AskStream`, with the run, the setting, the decision and
its object (subtask ids and estimate, or paths and merge commit), so the
orchestrator's review reads them beside `rule_answered` rows.

## Reuse record

- `Lagrange.Loop.PlanCheck`: adopted to check a split.
- `Runner.subtasks/2` and the `add_subtask/4` placement: adopted for the
  next free ids and the line position.
- `Lagrange.Loop.BaseRule.attempt/4`: adopted, tried first.
- The answer's conflict prompt and failure checks of `coding-loop/FR-382`:
  adopted for the merge turn.
- `Lagrange.Loop.AskStream.rule_answered/4`: its row shape adopted for
  `standing_decided`.
- The steward's overflow choice (`steward-the-loop-host-by-a-written-policy`,
  D2): considered and not adopted (D2).
- `notice-a-loop-host-idle-behind-asks`, `react` under a standing grant:
  considered and not adopted; it acts after the ask is raised and needs
  the orchestrator.

## Risks / Trade-offs

- [A planner writes many small subtasks] → Each needs a Verify step and
  an estimate, and the plan check refuses an empty one; the metric
  watches the converged share.
- [An agent merge that compiles but changes behaviour] → The finish gate
  grades the whole tree before landing, and the reserve keeps critical
  changes for a person.
- [A loop with the setting decides what the owner meant to see] → Every
  decision has a row, and the person can set `:ask` at any time.

## Migration Plan

No data migration. Unset, the loop behaves as today. Rollback: remove
`standing:`; the old runner ignores `decided_by` and `resolved_by`.

## Open questions

Decided 2026-11-15 by a person (standing permission 13): each
recommendation below is taken.

- Set `standing: [overflow: :split, base_moved: :merge]` in this
  repository's `.gatehouse.exs` (task 4.1)? Recommendation: yes, with
  `reserve: [:critical]`.
- Set it in RESHER? Recommendation: yes for `overflow: :split` and
  `base_moved: :merge`, with `reserve: [:critical]`, after the first 20
  Lagrange decisions meet the metric. RESHER keeps money and stock
  changes `critical`.

## Evidence

MEASURED 2026-11-15 (orchestrator's report, Lagrange loop store): 36
runs waiting on "choose continue, split or rewrite ... (no estimate of
the rest)" and one on "base main moved", out of 125 converged; RESHER
loop store: 9 runs waiting on overflow. MEASURED 2026-11-15 in this
repository at `server/main` by reading
`packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `config.ex`:
`overflowed/7` parks both `split` and `choose`, `BaseRule.attempt/4` is
the only path that resolves a conflict before a task's turn, and
`Config` holds no setting for either decision. Records:
`docs/agents/measurements.md`.
