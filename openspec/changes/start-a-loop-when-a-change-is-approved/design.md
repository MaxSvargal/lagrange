## Context

A loop takes a change whose design, tasks and contract exist, runs its
tasks, has it reviewed and archives it (`run-a-change-through-a-coding-loop`).
People write the proposal and specs and approve the change
(`keep-people-on-the-specs-and-agents-on-the-code`). This change decides
what starts a loop, what may run beside what, who plans, and what the
loop does when nothing may start.

## Decisions

- **The trigger is the status on the base, not a push.** The watch reads
  the base after a fetch, so only what reached the base counts. Each start
  is a run event naming the commit it read.
- **Start when the dependencies are archived.** `depends_on` is already
  each change's own statement of order; "archived on the base" is the
  only state that means the dependency's code and specs are in. A
  dependency that names no change on the base is a finding of the derived
  roadmap, and the dependent change waits.
- **Radius decides the finish, not the start.** Under the amended
  Principle X a person approves every change before it starts; a
  `critical` change then gets a reviewer on another model and the radius's
  finish gates. A watch that refused `critical` would leave 61 of RESHER's
  82 changes to hand starts.
- **Two fields carry the parallelism rules.** `stream:` names work that
  must not run side by side (one writer of a register, one area of the
  schema); `exclusive: true` names a change that runs alone. Rules
  written as prose in a roadmap become these two fields, so the watch and
  the derived roadmap read the same thing. Among startable changes the
  watch takes the earliest wave of the derived roadmap, then the change
  id.
- **Planning runs on drafts, and approval follows planning.** A person
  approves a change once, with its design, tasks and contract present.
  So the loop plans before approval: the plan run writes the three files
  on `plan/<change>/<run>`, its check is `openspec validate --strict` plus
  the product's process gate and fails on any other file, and the graded
  plan reaches the base the way a finished change does (rebase, gate,
  fast-forward), still a draft. `plan: ready` asks for a new plan of a
  change that already has one; the merge clears it.
- **Approval is a command.** The loop never approves. The person runs
  `mix gatehouse.openspec.approve`, or the chat calls the loop's `approve`
  tool, which is not pre-approved, so the person confirms each call.
  Every agent session the loop starts has `GATEHOUSE_ACTOR=agent` and no
  access to the loop's MCP server.
- **Idle is a report and bounded chores, never invented work.** When
  nothing can start and no loop is live, the loop has nothing the person
  approved to do. It tells the person once per base commit what is
  waiting on them, and runs the product's `on_idle` commands (a mutation
  sweep, a dependency audit) once per base commit within the limits.
  Their findings are reports; a person turns one into a change.

## Reuse record

- The loop's flow, check, repair, asks, finish, `on_wait` and limits
  (`run-a-change-through-a-coding-loop`).
- `mix gatehouse.openspec.approve` (`verification/FR-1008`).
- The derived waves and findings (`derive-the-roadmap-from-change-metadata`).
- `gatehouse_openspec`'s tree and the dialect mapping
  (`read-a-products-openspec-dialect`); the base ref from
  `verification/FR-1003`.

## Risks / Trade-offs

- **An approval starts work at once.** That is the point; `pause --all`
  holds it.
- **A planner writes tasks the person would not.** The person reads the
  plan before approving; the approve command prints what it approves.
- **A wrong `depends_on` starts a change too early.** The derived roadmap
  shows the order before approval, and the change's own gate fails on a
  missing dependency's code.

## Enforcement

The start rule is one function over the base's metadata and the live
loops, tested per scenario. The planner's limit to three files is its
check, which the runner runs. Approval is refused to an agent actor by
the command and the status check (`verification/FR-1008`, `FR-1009`).

## Open Questions

None.
