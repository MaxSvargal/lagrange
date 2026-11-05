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
  loop for each approved change whose every `depends_on` is archived on
  the base. Blast radius does not decide whether the watch starts a
  change, only how it is finished (`coding-loop/FR-019`, `FR-020`).
- **Small changes in one package run as a line**: one worktree, one
  `deps` and `_build`, each change on its own branch with its own
  sessions, review and landing (`coding-loop/FR-038`).
- **Parallel work follows locks derived from the contracts**
  (`verification/FR-1025`): one loop at a time changes a resource's shape.
  `stream:` only
  groups; `exclusive: true` stays as a person's override. `status` names
  the lock each waiting change waits on.
- **The loop plans drafts.** The watch starts a plan run for a draft on the
  base that is not planned (`verification/FR-1011`), or that carries
  `plan: ready`. The plan run is a coder run whose check allows only
  design, tasks and contract; the runner grades them and brings them to
  the base. The change stays a draft.
- **A person approves by name** with `mix gatehouse.openspec.approve`
  (`verification/FR-1008`), or through the loop's MCP tool calling it. The
  next watch starts what was approved.
- **When nothing can start, the loop says so once.** It sends one digest
  per base commit through `on_wait`, holding what `status`'s inbox holds:
  open asks and change requests, drafts waiting for approval, and
  approved changes that wait with the reason.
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
- **Deferred:** `on_idle` chores and the steward, the spec review before
  approval (`coding-loop/FR-027`), and shared write locks for `critical`
  changes; see the design's Deferred section.

## Non-Goals

- A trigger on push, a hook in the remote, or a webhook.
- A plan run that writes or edits a proposal or specs.
- Approving from an agent's judgment (`verification/FR-1009`). Approval of
  maintenance by a person's standing rule is
  `approve-small-work-by-a-standing-rule`.
- A committed roadmap file (`derive-the-roadmap-from-change-metadata`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-015` to `coding-loop/FR-018`,
  `coding-loop/FR-025`, `coding-loop/FR-038` to `coding-loop/FR-041`.

## Impact

- `packages/lagrange_loop`: the watch and its lock table, lines, the
  plan run, the waiting digest, `plan`, `watch` and `roadmap` mix tasks,
  MCP tools `plan`, `approve`, `roadmap` and `watch status`; `loop:` keys
  `line_tasks`, `finish: [shape:]` and `followups_max`; the closing
  note's and the verdict's schemas gain items and decisions.
- `packages/gatehouse_openspec`: none here; the locks come from
  `infer-dependencies-from-contracts`.

## Consumers

- RESHER: its 82 drafts already hold design, tasks and contract, so the
  watch plans none until a new draft lands; its owner approves a wave with
  one command, and its roadmap's shape rules become locks read from the
  contracts; its register rules stay as a person's `exclusive:` until
  shared write locks are built. Cost: none beyond accurate `resources:`
  operations. Escape hatch: do not run the watch.
- axonn, Reelsberry. Cost: none until they adopt the package.
