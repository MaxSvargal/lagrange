## Why

`run-a-change-through-a-coding-loop` starts a loop when a person runs
`mix lagrange.loop run CHANGE`, from a terminal or a chat
(`drive-a-loop-from-a-chat-within-limits`). RESHER's
owner described the work on 2026-11-04 and 2026-11-05: people write and
approve specifications in sessions, and everything after that, planning,
code, review and archive, runs by itself. Three things are missing:

- **Nothing starts a loop by itself.** A person who approved a wave still
  has to open a chat and start each change, and a change approved at
  night waits for the morning.
- **Planning has no runner.** A draft with a proposal and specs still
  needs `design.md`, `tasks.md` and a contract before a loop can take it.
- **A risk a coder or reviewer names is lost when the change lands.**
  A closing note's "what is fragile" (`coding-loop/FR-033`) and a
  reviewer's non-blocking remark go to a run event and nowhere else. On
  2026-11-05 Lagrange's lanes left 30 such items as prose in session
  notes; of 25 checked against `main`, 21 held in whole or in part, and
  turning them into drafts took a session of its own.
- **Nothing says what may run next, or what to do when nothing may.** The
  order lives in each change's `depends_on`, and RESHER also keeps it in a
  hand-written roadmap with its own parallelism rules, which already
  disagrees with the metadata for 14 changes (2026-11-05).

A push must not be the trigger: a push is a person's act for other
reasons too. The trigger is the change's status on the base.

## What Changes

- **`mix lagrange.loop watch`** reads the base at an interval and starts a
  loop for each approved, planned change whose every `depends_on` is
  archived on the base, by `priority:` and then change id. Blast radius does not decide whether the watch starts a
  change, only how it is finished (`coding-loop/FR-019`, `FR-020`).
- **Small changes in one package run as a line**: one worktree, one
  `deps` and `_build`, each change on its own branch with its own review
  and landing, and coder sessions batched across the line's changes by
  `coding-loop/FR-051` (`coding-loop/FR-038`).
- **The orchestrator sets the order** (`coding-loop/FR-055`): `priority`
  writes `priority:` in a change's metadata on the base in one commit
  naming who set it.
- **Parallel work follows locks derived from the contracts**
  (`verification/FR-1025`): one loop at a time changes a resource's shape.
  `stream:` only
  groups; `exclusive: true` stays as a person's override. Changes that
  generate migrations or resource snapshots take one migration lock, so
  they run and land one at a time. `status` names the lock each waiting
  change waits on.
- **The loop plans what a person approved.** A person approves a
  change's proposal and specs by name with `mix gatehouse.openspec.approve`
  (`verification/FR-1008`), or through the loop's MCP tool calling it.
  The watch then starts a plan run (`coding-loop/FR-017`): one planner
  session per change, on the `planner:` model, that invokes the
  product's own planning skill (`openspec-propose`, or
  `openspec-update-change` for a revision) and whose check allows only
  design, tasks and contract. Each task carries a token estimate the
  check holds under a share of the session budget, so batches rotate at
  task boundaries.
- **The plan needs no second approval by default**
  (`coding-loop/FR-027`, `loop: [plan_approval: :auto]`). A reviewer that
  did not write the plan judges it; with no finding, no edit to specs and
  no contract wider than the proposal, the runner lands it with the
  change still approved, in a commit that names the person's rule, and
  the next watch starts the change. Anything else lands the plan as a
  draft with one question to a person. `plan_approval: :human` keeps
  today's two approvals.
- **An update reaches a running change at the next task boundary**
  (`coding-loop/FR-042`). Edits to the proposal or specs and notes queue
  in order, the planner revises the plan once with all of them, finished
  tasks stay finished unless their scenarios changed, and the runner
  reports what changed. A task that overflowed its session comes back to
  the planner the same way, to be split or kept with a stated reason. An
  update to a landed change becomes a new draft.
- **When nothing can start, the loop says so once.** It builds one
  digest per base commit holding what `status`'s inbox holds: open asks
  and change requests, drafts waiting for approval, and approved changes
  that wait with the reason. The orchestrator gets all of it; the person
  gets the escalation items and a count of the rest
  (`coding-loop/FR-054`).
- **The reviewer decides every risk a closing note names**
  (`coding-loop/FR-040`): fix it now, the default inside the change's
  contract, or defer it with a reason; the reviewer reads the diff
  itself, and a risk it finds that no note named counts against the
  notes in `status`.
- **A deferred risk lands as a draft** (`coding-loop/FR-041`): written in
  the archive commit with its evidence, or added to an open draft that
  holds the same evidence, listed in the inbox, never approved by the
  loop. Past `loop: [followups_max:]` open follow-ups, the watch starts
  and plans only follow-ups.
- **`roadmap`** passes `mix gatehouse.openspec.roadmap --json` through to
  a chat (`coding-loop/FR-039`).
- **Deferred:** `on_idle` chores and the steward, and shared write locks
  for `critical` changes; see the design's Deferred section.

## Non-Goals

- A trigger on push, a hook in the remote, or a webhook.
- A plan run that writes or edits a proposal or specs.
- Approving a proposal or specs from an agent's judgment
  (`verification/FR-1009`). The plan's approval under `:auto` comes from
  the person's rule and the person's approval of the specs, not from the
  reviewer; the reviewer can only send the plan back to a person.
  Approval of maintenance by a person's standing rule is
  `approve-small-work-by-a-standing-rule`.
- A committed roadmap file (`derive-the-roadmap-from-change-metadata`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-015` to `coding-loop/FR-018`,
  `coding-loop/FR-025`, `coding-loop/FR-027`, `coding-loop/FR-038` to
  `coding-loop/FR-042`, `coding-loop/FR-055`.

## Impact

- `packages/lagrange_loop`: the watch and its lock table, lines, the
  plan run, the waiting digest, `plan`, `watch` and `roadmap` mix tasks,
  MCP tools `plan`, `approve`, `priority`, `roadmap` and `watch status`;
  `loop:` keys `line_tasks`, `finish: [shape:]`, `followups_max`,
  `plan_approval`, `migration_paths`, `task_share` and `skills: [plan:,
  replan:]`; the closing
  note's and the verdict's schemas gain items and decisions.
- `packages/gatehouse_openspec`: none here; the locks come from
  `infer-dependencies-from-contracts`.

## Consumers

- RESHER: its 82 drafts already hold design, tasks and contract, so the
  watch plans none until a new draft lands; its owner approves a wave with
  one command, and a new draft's plan comes from RESHER's own
  `openspec-propose` skill under its `CLAUDE.md` and hooks, and its roadmap's shape rules become locks read from the
  contracts; its register rules stay as a person's `exclusive:` until
  shared write locks are built. Cost: none beyond accurate `resources:`
  operations. Escape hatch: do not run the watch.
- axonn, Reelsberry. Cost: none until they adopt the package.
