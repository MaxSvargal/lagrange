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

- **Every named risk is decided, and fixing is the default.** The
  closing note (`coding-loop/FR-033`) already says what is fragile; it
  now lists each risk as an item, and the reviewer (`coding-loop/FR-019`)
  decides each one. The note is input, not proof: the reviewer reads the
  diff itself, and its findings say which note item they answer. Inside
  the change's contract, meaning a scenario id in its contract or a file
  its diff changes, fixing is the default, because the change is already
  open and its coder already holds the context; deferring needs a stated
  reason, and a deferral without one goes to the repair run as `fix`.
  An item whose fix would change the change's own specification is a
  change request (`coding-loop/FR-035`), which has its own checks and
  exceptions; a follow-up is never a way round them. Alternatives: let
  the coder file its own drafts (rejected: a coder would grade its own
  deferral); send every item to a person (rejected: the owner wants no
  person between a named risk and its record).
- **A deferral is a draft on the base, written by the runner.** The
  runner writes it in the archive commit (`coding-loop/FR-020`) as
  `GATEHOUSE_ACTOR=runner`, so it lands with the change it came from and
  the archive commit's body links the two. It is a draft only: approval
  stays with a person (`coding-loop/FR-018`), and a draft with specs is
  planned by the plan run like any other (`coding-loop/FR-017`).
  Proposed spec text passes the deterministic checks of a change
  request (`coding-loop/FR-035`) or is left out, so a follow-up never
  lands a spec the id check rejects. Before writing, the runner matches
  the item against open drafts: by the reviewer's named match, and always
  by a shared scenario id or test, the evidence two descriptions of one
  problem share. A match adds the evidence to that draft, so a problem
  seen twice gains weight instead of a twin. Which drafts are follow-ups
  is the run table's record, not a metadata key, so no dialect changes.
- **A backlog limit turns the loop to its own debt.** Past
  `followups_max` open follow-ups (default 10), the watch starts and
  plans only follow-ups, and the inbox shows the count. Live loops finish.
  Ten is a guess: two waves of RESHER's size, with a count a person reads
  at a glance; the metric below decides whether it moves.

## Metrics and removal rules

A line encodes one assumption: setup before the first turn is a large
share of a small change's wall time. Each change's run events record the
wall time from its start to its first coder turn; over the last 20
changes, if a change in a line does not reach its first turn at least
30% sooner than a change run alone, the watch should stop forming lines
(set `line_tasks: 0`). Checked again when the build changes.

Closing-note items encode the assumption that a coder can name the
risks it leaves. `status` shows the share of the reviewer's blocking
findings that no note item named (`coding-loop/FR-040`); over the last 20
reviewed changes, above one half names the rule "closing notes miss what
review finds", and the note's items should be dropped from the
reviewer's prompt, which then judges the diff alone. Follow-ups encode
the assumption that deferred risks are real: when, over the last 20
follow-up drafts, more than half are removed without being approved,
lower `followups_max` or stop writing follow-ups, and say which in the
rule's place.

## Reuse record

- The loop's flow, check, repair and asks
  (`run-a-change-through-a-coding-loop`); holds, `on_wait`, limits and
  the MCP server (`drive-a-loop-from-a-chat-within-limits`); landing
  (`review-and-land-a-finished-change`).
- `mix gatehouse.openspec.approve` (`verification/FR-1008`).
- "Planned" and "maintenance" (`verification/FR-1011`); the locks
  (`verification/FR-1025`).
- `gatehouse_openspec`'s tree and metadata reader
  (`read-a-products-openspec-dialect`); the base ref from
  `verification/FR-1003`.
- For follow-ups: the closing note and its schema (`coding-loop/FR-033`),
  the reviewer's verdict, findings and repair run (`coding-loop/FR-019`),
  the archive commit (`coding-loop/FR-020`) and landing
  (`coding-loop/FR-032`), the change request's deterministic checks
  (`coding-loop/FR-035`), the inbox (`coding-loop/FR-037`), the status
  metrics and removal rules (`coding-loop/FR-034`), the plan run
  (`coding-loop/FR-017`) and approval (`coding-loop/FR-018`). Nothing new
  decides, approves or lands; the only new parts are the items in two
  schemas, the match, and the limit.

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
A verdict that leaves a note item undecided fails the verdict's schema
check and counts as `unknown` (`coding-loop/FR-040/S3`); the in-contract
test is a function over the item's evidence, the contract and the diff,
not the reviewer's judgment. The follow-up drafts are written by the
runner, not an agent, and their spec text passes the same checks as a
change request before it lands.

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `learn-from-each-incident` (`verification/FR-1015`) promotes a
  recurring or costly failure and prints a capped draft from it; that
  change owns promotion and the weekly cap. Lesson drafts from the loop
  wait for the deferred steward; until then a person runs
  `mix lagrange.lessons`.
- `learn-from-each-incident` also drafts from failures; a follow-up
  drafts from a reviewer's decision on a landing change. Both write
  drafts a person approves; the match of `coding-loop/FR-041` reads
  every open draft, so a lesson draft holding the same evidence takes
  the follow-up's evidence instead of gaining a twin.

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
