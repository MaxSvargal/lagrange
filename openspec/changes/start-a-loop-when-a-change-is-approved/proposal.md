## Why

`run-a-change-through-a-coding-loop` starts a loop when a person runs
`mix lagrange.loop run --change ID`, from a terminal or a chat. RESHER's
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
- **Parallel work follows two metadata fields.** At most one live loop per
  `stream:`; a change with `exclusive: true` runs alone. With neither, the
  machine's limits are the only bound.
- **The loop plans drafts.** The watch starts a plan run for a draft on the
  base that has a proposal and specs but lacks design, tasks or contract,
  or that carries `plan: ready`. The planner writes only those three
  files; the runner grades them and fast-forwards the base. The change
  stays a draft.
- **Approval is one person's act for many changes**:
  `mix gatehouse.openspec.approve --ready` (`verification/FR-1008`), or the
  loop's MCP tool calling it. The next watch starts what it approved.
- **When nothing can start, the loop says so once and does useful idle
  work.** It sends one digest through `on_wait`: open asks and change
  requests, drafts waiting for approval with their review findings, and
  approved changes blocked with their blocker. Then it runs the product's
  `on_idle` commands within the limits, and a steward turns their findings
  into maintenance drafts without specifications, bounded by how many are
  open, how many a person closed, and tokens.
- **An agent reviews each draft's specification before approval**, and its
  findings reach the person in the digest and in `approve`'s output.
- Status, dependencies, `stream`, `exclusive` and the marker are read
  through the product's dialect (`verification/FR-999`).

## Non-Goals

- A trigger on push, a hook in the remote, or a webhook.
- A planner that writes or edits a proposal or specs, or a steward that
  writes specs.
- Approving from an agent's judgment: an agent actor cannot approve
  (`verification/FR-1009`).
- A committed roadmap file. What runs next is derived
  (`derive-the-roadmap-from-change-metadata`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-015` to `coding-loop/FR-018`,
  `coding-loop/FR-025` and `coding-loop/FR-027`.

## Impact

- `packages/lagrange_loop`: the watch, the planner role and its flow, the
  idle digest, `plan` and `watch` mix tasks, MCP tools `plan`, `approve`
  and `watch status`.
- `packages/gatehouse_openspec`: none; `stream:` and `exclusive:` come from
  `derive-the-roadmap-from-change-metadata`.

## Consumers

- RESHER: its 82 drafts already hold design, tasks and contract, so the
  watch plans none until a new draft lands; its owner approves a wave with
  one command, and its roadmap's stream and register rules become
  `stream:` and `exclusive:` on the changes. Cost: one metadata pass over
  82 files, done by `--fix` from a mapping the owner approves. Escape
  hatch: do not run the watch.
- axonn, Reelsberry. Cost: none until they adopt the package.
