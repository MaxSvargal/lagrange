## Context

A loop takes a change whose design, tasks and contract exist, runs its
tasks (`run-a-change-through-a-coding-loop`), has it reviewed and
archives it (`review-and-land-a-finished-change`).
People write the proposal and specs and approve the change
(`keep-people-on-the-specs-and-agents-on-the-code`). This change decides
what starts a loop, what may run beside what, who plans, and what the
loop does when nothing may start. The owner's simplification review
(2026-11-05) cut it to the watch, shape locks, lines of small changes, a
light plan run, the approve tool, the waiting digest and the roadmap; the
rest is deferred below.

## Decisions

- **The trigger is the status on the base, not a push.** The watch reads
  the base after a fetch, so only what reached the base counts. Each start
  is a run event naming the commit it read.
- **Start when the dependencies are archived.** `depends_on` is each
  change's own statement of order; "archived on the base" is the only
  state that means the dependency's code and specs are in.
- **Radius decides the finish, not the start.** A person approves every
  change before it starts; every change then gets the reviewer on the
  other model (`coding-loop/FR-019`), and a `critical` one the radius's
  finish commands. A watch that refused
  `critical` would leave 61 of RESHER's 82 changes to hand starts.
- **Locks, not streams, bound parallel work.** Two loops collide when both
  change one resource's shape (a migration, a posting branch). That fact
  is in the contracts, as a resource listed `modified` or `removed`, so
  the lock is derived there (`verification/FR-1025`) and a person writes
  no parallelism rule. A `stream:` that blocked starts would serialize
  work that touches different resources. A shape change also runs `finish: [shape:]`, the product's check that the
  whole schema still fits together. `exclusive: true` is for the case no
  contract shows, set by a person. Among startable changes the watch takes
  change-id order, the order people number their work in.
- **Planning runs on drafts, and approval follows planning.** A person
  approves a change once, with its design, tasks and contract present.
  The plan run is a coder run, not a third role: the loop has two agent
  roles, a coder that writes and a reviewer that cannot, and the check
  decides which paths a coder may touch. It writes the three files on
  `plan/<change>/<run>`; its check
  is `openspec validate --strict` plus the product's process gate and
  fails on any other file; the plan lands on the base as a finish does
  (`coding-loop/FR-032`), without the archive. `plan: ready` asks for a new
  plan; the merge clears it.
- **Three actors.** Agent sessions run as `agent` without the loop's MCP
  server; the loop's own commits (plans, archives) run as
  `runner`; the chat's `approve` tool runs as the person. The harness
  asks before each call of a tool that is not pre-approved; nothing in
  the command can tell that call from the person's keystroke, the gap
  `keep-people-on-the-specs-and-agents-on-the-code` records.
- **Idle is a report.** When nothing can start and no loop is live, the
  loop tells the person once per base commit what waits on them: the
  same items as `status`'s inbox (`coding-loop/FR-037`), so a chat and
  the digest never disagree. Chores and a steward are deferred.
- **A line shares the build, not a session.** Small changes in one
  package mostly cost the worktree, `deps` and `_build` before the first
  turn; a line pays that once (`coding-loop/FR-038`). Sessions stay one
  per task (`coding-loop/FR-033`): a session shared across changes would
  carry one change's wrong turns into the next, the context rot and
  debugging decay the core's design cites. Each change keeps its own
  branch, review and finish gate, so a line never lands two changes as
  one, and a park holds only the changes that need the parked one. A
  dependent change's branch starts from its dependency's, so it sees the
  code it depends on before that code lands; if the dependency's landing
  rebases, the dependent's rebase follows at its own landing. The owner
  first asked for one coder session per line; the evidence pass
  (2026-11-05) kept only the shared build.
- **The roadmap is passed through.** `roadmap` prints what
  `mix gatehouse.openspec.roadmap --json` prints, so a chat sees waves
  without a second MCP server and the loop holds no copy of the rule.

## Metrics and removal rules

A line encodes one assumption: setup before the first turn is a large
share of a small change's wall time. Each change's run events record the
wall time from its start to its first coder turn; over the last 20
changes, if a change in a line does not reach its first turn at least
30% sooner than a change run alone, the watch should stop forming lines
(set `line_tasks: 0`). Checked again when the build changes.

## Reuse record

- The loop's flow, check, repair and asks
  (`run-a-change-through-a-coding-loop`); holds, `on_wait`, limits and
  the MCP server (`drive-a-loop-from-a-chat-within-limits`); landing
  (`review-and-land-a-finished-change`).
- `mix gatehouse.openspec.approve` (`verification/FR-1008`).
- "Planned" and "maintenance" (`verification/FR-1011`); the locks
  (`verification/FR-1025`).
- `gatehouse_openspec`'s tree and the dialect mapping
  (`read-a-products-openspec-dialect`); the base ref from
  `verification/FR-1003`.

## Risks / Trade-offs

- **An approval starts work at once.** That is the point; `pause --all`
  holds it.
- **A plan run writes tasks the person would not.** The person reads the
  plan before approving.
- **A contract that omits a shape change lets two loops collide.** The
  finish's rebase and gate still catch a conflict.
- **A line's dependent waits on its dependency's landing.** A dependency
  that parks holds its dependents; independent changes of the line go on.

## Enforcement

The start rule is one function over the base's metadata, the locks and the
live loops, tested per scenario. The plan run's file limit is its check,
which the runner runs. Approval is refused to an agent
by the command and the status check (`verification/FR-1008`, `FR-1009`).

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `learn-from-each-incident` (`verification/FR-1015`) promotes a
  recurring or costly failure and prints a capped draft from it; that
  change owns promotion and the weekly cap. Lesson drafts from the loop
  wait for the deferred steward; until then a person runs
  `mix lagrange.lessons`.

## Deferred

- **`on_idle` chores and the steward** (`coding-loop/FR-025/S3` to `S6`,
  the `close` command, `minimal_schema` and the `steward_*` keys). No
  product has idle time to fill yet: RESHER's 82 drafts are planned and
  approved in waves. Build when a product's watch idles more than a
  quarter of a week with approved work exhausted, and its maintenance
  findings (`mix lagrange.maintain --json`) are not acted on otherwise.
- **The spec review before approval** (`coding-loop/FR-027`, its
  `review.md` and its scenarios `S1` to `S4`; the id stays reserved).
  `openspec validate --strict`, the process gate and the id check cover a
  draft. Build it as the reviewer's third input
  (`review-and-land-a-finished-change`) when change requests whose fault
  layer is Plan or Spec reach more than one in five changes.
- **Shared write locks for `critical` changes** (`critical_writers`, the
  former `FR-016/S4`) and the contract key `writes:`. One shape lock per
  resource is the collision the contracts can show today; build them
  when two `critical` loops writing one register collide at a landing.

## Open Questions

None.
