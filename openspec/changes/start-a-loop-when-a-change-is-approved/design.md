## Context

A loop takes a change whose design, tasks and contract exist, runs its
tasks (`run-a-change-through-a-coding-loop`), has it reviewed and
archives it (`review-and-land-a-finished-change`).
People write the proposal and specs and approve the change
(`keep-people-on-the-specs-and-agents-on-the-code`). This change decides
what starts a loop, what may run beside what, who plans, and what the
loop does when nothing may start.

## Decisions

- **The trigger is the status on the base, not a push.** The watch reads
  the base after a fetch, so only what reached the base counts. Each start
  is a run event naming the commit it read.
- **Start when the dependencies are archived.** `depends_on` is each
  change's own statement of order; "archived on the base" is the only
  state that means the dependency's code and specs are in.
- **Radius decides the finish, not the start.** A person approves every
  change before it starts; a `critical` change then gets a reviewer on
  another model and the radius's finish commands. A watch that refused
  `critical` would leave 61 of RESHER's 82 changes to hand starts.
- **Locks, not streams, bound parallel work.** Two loops collide when both
  change one resource's shape (a migration, a posting branch) or when two
  critical changes write one register. Both facts are in the contracts, so
  the locks are derived there (`verification/FR-1025`) and a person writes
  no parallelism rule. A `stream:` that blocked starts would serialize
  work that touches different resources. A shared write lock with a small
  cap keeps critical reconciliation tractable without serializing it. A
  shape change also runs `finish: [shape:]`, the product's check that the
  whole schema still fits together. `exclusive: true` is for the case no
  contract shows, set by a person. Among startable changes the watch takes
  change-id order, the order people number their work in.
- **Planning runs on drafts, and approval follows planning.** A person
  approves a change once, with its design, tasks and contract present.
  The plan run writes the three files on `plan/<change>/<run>`; its check
  is `openspec validate --strict` plus the product's process gate and
  fails on any other file; the plan lands on the base as a finish does
  (`coding-loop/FR-032`), without the archive. `plan: ready` asks for a new
  plan; the merge clears it.
- **Three actors.** Agent sessions run as `agent` without the loop's MCP
  server; the loop's own commits (plans, `review.md`, archives) run as
  `runner`; the chat's `approve` tool runs as the person. The harness
  asks before each call of a tool that is not pre-approved; nothing in
  the command can tell that call from the person's keystroke, the gap
  `keep-people-on-the-specs-and-agents-on-the-code` records.
- **Idle is a report, bounded chores and a bounded steward.** When
  nothing can start and no loop is live, the loop tells the person once
  per base commit what waits on them and runs the product's `on_idle`
  commands (`mix lagrange.maintain --json`, a mutation sweep with
  `--to-task`, the `unlinked:` baseline rows, the loop report's hotspots).
  Each runs in its own worktree of the base: `lagrange.maintain` needs a
  clean root and creates a `maintenance/<date>` branch, and the person's
  checkout must stay untouched.
- **A steward drafts small work only.** Its drafts take the maintenance
  shape of `verification/FR-1011`, on the product's minimal schema:
  proposal and tasks, `skip_specs: true`, `origin: agent`, no specs and no
  contract, since specifications are the person's. Their gate is the
  finish's own: paths, size, tests, and mutation where an approval rule
  asks (`approve-small-work-by-a-standing-rule`); they get no spec review.
  The steward stops on its own record: three drafts in a row a person
  closed mean its findings are not worth a person's time.
- **A planned draft is reviewed before it is approved.** A person approves
  a specification without reading code, so the specification is where a
  second look pays most. Findings land in `review.md` on the base, where
  `approve` prints them; they never block the person. A commit that only
  writes `review.md` starts no review, or the reviewer would review
  itself.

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
- **A planner writes tasks the person would not.** The person reads the
  plan and its `review.md` before approving.
- **A contract that omits a write lets two critical loops collide.** The
  finish's rebase and gate still catch a conflict; the infer check flags a
  critical contract with no `writes:`.

## Enforcement

The start rule is one function over the base's metadata, the locks and the
live loops, tested per scenario. The planner's and steward's file limits
are their checks, which the runner runs. Approval is refused to an agent
by the command and the status check (`verification/FR-1008`, `FR-1009`).

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `learn-from-each-incident` (`verification/FR-1015`) promotes a
  recurring or costly failure and prints a capped draft from it; that
  change owns promotion and the weekly cap, so a product that wants
  lesson drafts lists `mix lagrange.lessons` as a `steward: true`
  `on_idle` command and the steward writes what it prints.

## Open Questions

None.
