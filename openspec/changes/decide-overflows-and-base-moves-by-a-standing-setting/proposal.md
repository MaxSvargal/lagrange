## Why

On 2026-11-15 the Lagrange loop had 36 runs waiting on the ask "choose
continue, split or rewrite ... (no estimate of the rest)" and one on
"base main moved"; the RESHER loop had 9 more on overflow (design.md,
Evidence). Each waits for a person, though the person's answer is
nearly always the same: split the rest of the task, or merge the base
and resolve the conflict.

- `coding-loop/FR-053` and `coding-loop/FR-243` park an overflow for a
  choice when the note gives no estimate of the rest, and park a `split`
  with an ask to split. The loop never splits a task itself, though the
  plan check already knows what a well-sized task is (`{tokens: N}`
  within `task_share`).
- `coding-loop/FR-253` parks a task on any base conflict that no rule of
  `coding-loop/FR-364` answers. `coding-loop/FR-382` already lets an
  agent resolve a conflicted merge, but only inside an answer's turn,
  after a person answered.
- No loop setting says which decisions the owner leaves to the loop. The
  `autonomy:` field of `.openspec.yaml` is a label the loop does not
  read.

## What Changes

- **A standing setting in the product's settings.** `loop: [standing:
  [overflow: :split | :ask, base_moved: :merge | :ask, reserve: [:critical],
  split_depth: 2]]`. Unset, every value is `:ask` and the loop behaves as
  today. Only a person sets it, since the settings file is read-only to
  agents.
- **The loop splits an overflow itself (`coding-loop/FR-469`).** Under
  `overflow: :split`, in place of the split or choose park, one planner
  turn writes subtasks of the rest, each with a `{tokens: N}` estimate the
  plan check accepts. The runner commits the split, records it with
  `decided_by: standing` and the summed estimate, and runs the subtasks in
  order. A failed or refused split, or a subtask past `split_depth`,
  keeps today's ask with the attempt named.
- **An agent resolves a base conflict (`coding-loop/FR-470`).** Under
  `base_moved: :merge`, in place of the conflict park, a coder turn
  resolves and commits the merge as `coding-loop/FR-382` describes, and
  the commit gate runs on the merged tree. Green, the task goes on; red,
  the branch resets and the ask stays, with the attempt named. One
  attempt per base commit, and never on a path reserved to a person.
- **Every decision is visible.** Both write a `standing_decided` row to
  the ask stream, beside the rule answers of `coding-loop/FR-364`.
- MODIFIED `coding-loop/FR-243` and `coding-loop/FR-253`: they park unless
  the standing setting decides.
- A person task sets the setting in this repository's `.gatehouse.exs`.

## Non-Goals

- Asks reserved to a person: a change request (`coding-loop/FR-005`), a
  test rewrite (`let-an-agent-rewrite-a-test-under-review`), a `{person:}`
  task, a contract dispute and a blocked note. The setting never decides
  them.
- The steward (`steward-the-loop-host-by-a-written-policy`). Its policy
  file and model may still answer other asks; this change decides two
  asks by a fixed rule, with no model judging the choice.
- Answers by a standing grant from the idle-host watch
  (`notice-a-loop-host-idle-behind-asks`, `react`). It stays for the asks
  this change leaves to a person.
- A halted turn with no note (`continue-a-halted-task-while-its-tree-advances`).
  It continues without a split and is not counted here.
- The `rewrite` outcome. It stays a planner's or reviewer's choice with a
  reason.

## Risks and decided questions

- A split that misjudges the rest costs one more overflow, which the
  depth limit stops at two levels (design.md, D3).
- An agent merge that passes the commit gate but breaks behaviour the
  gate does not test. The finish gate still runs on the whole tree before
  landing, and the reserve keeps `critical` changes for a person (D5).
- Open for the person: whether to set `standing:` in this repository and
  in RESHER, and which radii to reserve (design.md, Open questions).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-243` and `coding-loop/FR-253`;
  ADDED `coding-loop/FR-469` and `coding-loop/FR-470`.

## Impact

- `packages/lagrange_loop`, the app `lagrange_loop`: `Lagrange.Loop.Config`
  (the `standing:` keys and their validation), `Lagrange.Loop.Runner`
  (the split and merge paths in place of the parks), `Lagrange.Loop.Prompt`
  (the planner prompt for a split and the merge prompt outside an answer),
  `Lagrange.Loop.PlanCheck` (called on the split), `Lagrange.Loop.AskStream`
  (the `standing_decided` row) and `Lagrange.Loop.BaseRule` (tried first).
- This repository's `.gatehouse.exs`, by a person.
- No resource, attribute or migration.

## Metric

- Runs waiting on an overflow ask: 36 in the Lagrange loop and 9 in the
  RESHER loop on 2026-11-15. Target under the setting: only the
  attempts that failed, each naming its finding.
- Runs waiting on a base conflict outside a reserved path: 1 on
  2026-11-15. Target 0.
- Share of standing splits whose subtasks converged without a further
  ask. Target 0.8 or more over the first 20.
