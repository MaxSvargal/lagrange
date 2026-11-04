## Context

A loop takes a change whose design, tasks and contract exist and runs its
tasks (`run-a-change-through-a-coding-loop`). People write the proposal
and specs in attended sessions. Between the two sit planning and the
approval, and the question of what starts the loop.

## Decisions

- **The trigger is the status on the base, not a push.** The watch reads
  the base ref, so only what a person merged counts, and a draft on a
  feature branch starts nothing. `status: approved` plus `autonomy:
  unattended` is already the repository's "ready for an agent"; the watch
  adds no new meaning to it. Alternative: a git hook or a webhook on push.
  Rejected: it fires on every push, needs the remote's configuration, and
  cannot tell a finished draft from a half-written one.
- **Autonomy decides who may start.** `autonomy` is derived from blast
  radius (`openspec/config.yaml`). An `attended` or `human-authored`
  change is never started by the watch, because those are the changes
  where a person must be present at the start. A person's `run` still
  starts them.
- **Planning is its own flow with its own branch.** A plan run writes
  `design.md`, `tasks.md` and the contract on `plan/<change>/<run>`, and
  its check fails on any edit to `proposal.md` or `specs/`, so the
  planner cannot rewrite what the person asked for. The check is the
  product's process gate (`grade-a-products-process-in-gatehouse-openspec`)
  plus `openspec validate --strict`. Repairs resume the planner's session
  as the coder's do.
- **Approval is a commit a person causes, on the plan branch.** Answering
  the plan's ask with approval writes `status: approved` there, with the
  person's name in the commit. The loop does not merge: a product's
  merges into its base are its people's, and some products protect the
  base. Merging the branch is the person's act that starts the watch.
- **A marker, not a guess, asks for planning.** A draft with a proposal
  and specs is not necessarily finished. `plan: ready` is set by the
  session that wrote the specs, so the watch never plans a draft someone
  is still writing. Alternative: plan every draft whose specs validate.
  Rejected: a valid draft is not a finished one.
- **The watch is a loop like the others.** It is paused by `pause --all`,
  starts no turn past the machine's limits, and each start it makes is a
  run event naming the ref and the commit it read.

## Reuse record

- The loop's flow, check, repair, asks and `on_wait`
  (`run-a-change-through-a-coding-loop`).
- `gatehouse_openspec`'s tree and the dialect mapping
  (`read-a-products-openspec-dialect`).
- The base ref from `verification/FR-1003`.

## Risks / Trade-offs

- **A merged approval starts work at once.** A person who merges an
  approved unattended change at night gets a loop at night. That is the
  point; `pause --all` holds it.
- **The interval delays a start.** A watch every five minutes starts a
  change up to five minutes after the merge.
- **A planner writes tasks the person would not.** The plan waits for a
  person, who reads the branch before approving.

## Enforcement

The watch's start rule is one function over the change's metadata and
the live loops, tested per scenario. The planner's limit to design, tasks
and contract is its check, which the runner runs; the planner has no tool
that reaches it. Approval goes through the ask, which only a person's
`answer` decides, as in `coding-loop/FR-009`.

## Open Questions

None.
