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
- **Parallel work follows locks derived from the contracts**
  (`verification/FR-1025`): one loop at a time changes a resource's shape,
  and at most two `critical` loops write the same resource. `stream:` only
  groups; `exclusive: true` stays as a person's override. `status` names
  the lock each waiting change waits on.
- **The loop plans drafts.** The watch starts a plan run for a draft on the
  base that is not planned (`verification/FR-1011`), or that carries
  `plan: ready`. The planner writes only design, tasks and contract; the
  runner grades them and brings them to the base. The change stays a
  draft.
- **A person approves by name** with `mix gatehouse.openspec.approve`
  (`verification/FR-1008`), or through the loop's MCP tool calling it. The
  next watch starts what was approved.
- **When nothing can start, the loop says so once and does useful idle
  work.** It sends one digest through `on_wait`: open asks and change
  requests, drafts waiting for approval with their `review.md`, and
  approved changes that wait with the reason. Then it runs the product's
  `on_idle` commands, each in its own worktree, and a steward turns their
  findings into maintenance drafts: a proposal and tasks, no specs, no
  contract, bounded by how many are open, how many a person closed, and
  tokens.
- **An agent reviews each planned draft's specification before
  approval**, and its findings land in the change's `review.md`.

## Non-Goals

- A trigger on push, a hook in the remote, or a webhook.
- A planner that writes or edits a proposal or specs, or a steward that
  writes specs.
- Approving from an agent's judgment (`verification/FR-1009`). Approval of
  maintenance by a person's standing rule is
  `approve-small-work-by-a-standing-rule`.
- A committed roadmap file (`derive-the-roadmap-from-change-metadata`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-015` to `coding-loop/FR-018`,
  `coding-loop/FR-025` and `coding-loop/FR-027`.

## Impact

- `packages/lagrange_loop`: the watch and its lock table, the planner role
  and its flow, the idle digest, the steward, the spec reviewer, `plan`,
  `close` and `watch` mix tasks, MCP tools `plan`, `approve` and
  `watch status`; `loop:` keys `critical_writers`, `minimal_schema`,
  `steward_open`, `steward_misses`, `steward_tokens` and `finish: [shape:]`.
- `packages/gatehouse_openspec`: none here; the locks come from
  `infer-dependencies-from-contracts`.

## Consumers

- RESHER: its 82 drafts already hold design, tasks and contract, so the
  watch plans none until a new draft lands; its owner approves a wave with
  one command, and its roadmap's register rules become locks read from the
  contracts. Cost: `writes:` added to the contracts of the critical
  changes. Escape hatch: do not run the watch.
- axonn, Reelsberry. Cost: none until they adopt the package.
