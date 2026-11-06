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
rest is deferred below. The owner's decisions of 2026-11-05 then made the
plan's approval automatic by default, had the loop run the product's own
skills, added the migration lock and the priority order, and queued
updates to a running change to its next task boundary.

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
  `priority:` first (lowest first, unset last; the key
  `verification/FR-1011` already reads), then change-id order, the order
  people number their work in.
- **One migration lock per repository.** Two changes that each generate a
  migration collide even when they touch different resources: both pick
  the next timestamp and both rewrite the snapshot directory, and the
  second landing's rebase then fails or, worse, passes with two
  migrations in the wrong order. A contract that lists any resource
  added, modified or removed takes the lock at start; a landing whose
  diff touches `loop: [migration_paths:]` (default `priv/repo/migrations`
  and `priv/resource_snapshots`) takes it before its rebase, which also
  covers a change whose contract missed the resource. Alternative: lock
  per migration directory (rejected: a product with one repo has one
  directory, so the result is the same with more configuration). Shared
  files that are not migrations stay with the shape locks
  (`verification/FR-1025`) and any write locks
  `infer-dependencies-from-contracts` adds; a lock on every file
  two contracts both name would serialize nearly all of RESHER's work.
- **A person approves the what; the plan follows under the person's
  rule.** The owner's decision (2026-11-05): the person approves the
  proposal and specs, and the planner writes design, tasks and contract
  with no second approval (`loop: [plan_approval: :auto]`, the default).
  The planner is its own role on the coder's machinery (owner's decision
  of 2026-11-05): its own model (`planner:`), the coder's prompt prefix,
  tools, budget and overflow rules, and a check that decides which paths
  it may touch. It writes, but never picks what runs and never approves:
  the check fails on any edit to the change's metadata, so the status,
  `priority:`, `depends_on` and `exclusive:` stay with the person and the
  orchestrator. It writes the three files on
  `plan/<change>/<run>`; its check is `openspec validate --strict` plus
  the product's process gate and fails on any other file; the plan lands
  on the base as a finish does (`coding-loop/FR-032`), without the
  archive. `plan: ready` asks for a new plan; the landing clears it.
  Under `:auto` the watch plans approved changes, and drafts wait for a
  person (`coding-loop/FR-017/S5`), so no compute goes to a proposal no
  one has accepted. Under `:human` it plans drafts as before.
- **How auto approval keeps `coding-loop/FR-018` and principle X.**
  FR-018 says the loop never sets a status to approved, and it still
  never does: the person's approval commit sets it, and the plan's
  landing keeps it. What the loop adds is a decision not to send the
  plan back. That decision is the person's, written once as
  `plan_approval: :auto` in `.gatehouse.exs`, the same shape as a
  standing rule (`approve-small-work-by-a-standing-rule`): the landing
  commit names the rule, the commit that last changed it and its author,
  so `git log` shows which person's rule let each plan through. The
  reviewer cannot approve; it can only return the plan to a person. The
  three returns are the cases where the plan says more than the person
  approved: any finding, an edit to specs (the check already refuses it,
  and the return names it), and a contract that names a resource or app
  the proposal and specs do not, or takes a shape lock on a change the
  proposal calls `contained`. Alternative: approve after the check alone
  (rejected: the check proves the plan is well formed, not that it plans
  the approved behaviour; the reviewer on the other model is the cheapest
  independent reader). Alternative: keep two approvals (kept as `:human`
  for products that want it).
- **One planner session per change** (`coding-loop/FR-017/S7`). A
  replan (an update, `plan: ready`, an overflow) is best done by the
  session that wrote the plan: it knows why each task has its size and
  which code it read to decide. Resuming it re-reads its transcript once
  without the cache, which costs less than a fresh session re-exploring
  the same code, as long as the transcript is under the soft share of
  the budget; past it, a fresh session starts from the last closing
  note, as a coder's does (`coding-loop/FR-033`). The engine resumes by
  session id (`resume_session_id:`), so nothing keeps a process alive
  between plan runs. Alternatives: a fresh planner per plan run
  (rejected: it re-explores what the first one read, and loses why it
  split); one planner for a whole line (rejected: one change's plan
  would ride into the next's, the same rot `coding-loop/FR-033` avoids
  for coders).
- **The planner sizes each task to the budget** (`coding-loop/FR-017/S6`).
  A batch session (`coding-loop/FR-051`) can rotate only at a task
  boundary, so a task larger than the room left forces a soft stop
  (`coding-loop/FR-053`). The planner writes `{tokens: N}` on each task,
  the context its coder adds to a session, and the check refuses a task
  with none or above `task_share` (default 0.25, 55000 of 220000). With
  a handoff and prefix near 30000 tokens, the soft share of 176000 then
  holds at least two tasks at the cap and more of the usual size, and a
  task at the cap still fits a fresh session with room for repairs. The
  estimate is a guess; the run events record it beside the actual size
  (`coding-loop/FR-052`), and `status` shows the misses by task kind
  (`coding-loop/FR-053`). Alternative: no estimate, rotate on the
  session's mean (rejected: the mean says nothing about the one large
  task that overflows). Alternative: the runner estimates from the
  task's write set (rejected for now: no data yet maps paths to tokens;
  the recorded actuals may later).
- **An overflow returns to the planner** (`coding-loop/FR-042/S4`,
  `S5`). The runner's defaults decide `continue` and `split`
  (`coding-loop/FR-053`); a `split`, and an outcome neither default
  decides, become a replan note at the next boundary like any update.
  The planner splits the rest around what the kept subtasks hold, or
  keeps the task whole with `{continue: REASON}` or `{rewrite: REASON}`.
  Only the planner or a reviewer chooses `rewrite`, and under `:auto`
  the plan reviewer (`coding-loop/FR-027`) reads that reason with the
  rest of the revised plan before any work is thrown away; the kept ref
  makes even a passed rewrite reversible.
- **The plan reviewer revives `coding-loop/FR-027`.** The id was reserved
  for a spec review before approval. Under `:auto` the same review now
  sits where it pays: after the plan, reading proposal, specs and plan
  together, before the change starts. It reuses the reviewer of
  `coding-loop/FR-019` with its read-only tools, other model and JSON
  verdict; nothing new judges.
- **The planner runs the product's own skill.** The plan run's first
  prompt invokes `openspec-propose` for a first plan and
  `openspec-update-change` for a revision (`loop: [skills: [plan:,
  replan:]]`), under the product's `CLAUDE.md`, hooks and settings, as
  the coder does (`coding-loop/FR-002`). A product's people and its
  loop then plan by the same rules, and a product that changes its
  planning skill changes both. A product with no such skill gets the
  built-in prompt.
- **An update waits for the task boundary** (`coding-loop/FR-042`). A
  task's session holds the plan it started with; changing the plan under
  it would leave the coder working to a contract that no longer exists,
  and the check would grade it against the new one. So edits and notes
  queue, coalesce, and apply between tasks: one runner commit brings the
  base's proposal and specs onto the run branch, and one replan run
  reads every queued note. A ticked task stays ticked unless a scenario
  it names changed, because its tests still prove the rest. Alternative:
  stop the loop and restart the change (rejected: it throws away the
  finished tasks the update did not touch). An update to an archived
  change is a new draft, because the archive is the record of what
  landed.
- **Roles and actors.** The roles are the owner's of 2026-11-05, set
  out in `drive-a-loop-from-a-chat-within-limits`: the person writes
  proposals and specs, decides the escalation items and accepts or
  rejects results; the orchestrator, the agent in the person's chat,
  approves what needs no person (`approve --by orchestrator`), sets
  `priority:` (`coding-loop/FR-055`) and answers the loop's questions it
  can (`coding-loop/FR-054`); the runner, code with no model, owns order,
  locks, the queue, batches, grading and landing; the planner writes
  plans; coders and reviewers work as their requirements say. Three
  actors carry that to git: agent sessions run as `agent` without the
  loop's MCP server; the loop's own commits (plans, archives) run as
  `runner`; the chat's `approve` and `priority` tools run outside
  `agent`, and their commits name `person` or `orchestrator`. The
  orchestrator runs only while a chat is open, so the watch never waits
  on it: an approval or priority it has not set yet simply leaves the
  order as the base holds it. No agent
  writes `contract.yaml`: the planner writes the proposed contract, and
  only the approve step moves it. The harness
  asks before each call of a tool that is not pre-approved; nothing in
  the command can tell that call from the person's keystroke, the gap
  `keep-people-on-the-specs-and-agents-on-the-code` records.
- **Idle is a report, addressed.** When nothing can start and no loop is
  live, the loop builds once per base commit the same items as
  `status`'s inbox (`coding-loop/FR-037`), so a chat and the digest never
  disagree. The orchestrator gets the whole digest as a notice; the
  person gets through `on_wait` only the escalation items and a count of
  what waits on the orchestrator (`coding-loop/FR-054`), so a person who
  opens no chat still learns that questions wait. Chores and a steward are deferred.
- **A line shares the build, and a batch may cross it.** Small changes
  in one package mostly cost the worktree, `deps` and `_build` before the
  first turn; a line pays that once (`coding-loop/FR-038`). The owner's
  decision A of 2026-11-05 also lets a coder session run a batch of
  tasks that share a write set or apps (`coding-loop/FR-051`), across
  the changes of one line, in run order, so the session's ramp-up (75 to
  100 KB of reading before the first edit, about seven minutes, in the
  2026-11-05 lanes) is paid once per batch rather than once per task.
  Earlier this decision kept sessions one per task, citing the context
  rot a shared session carries; the batch keeps that risk small instead
  of avoiding it: the budget bounds the context (`coding-loop/FR-052`),
  a park or a restart ends the batch, and a switch of change happens only
  at a task boundary with the prompt naming the new branch and the files
  that differ. Each change keeps its own
  branch, review and finish gate, so a line never lands two changes as
  one, and a park holds only the changes that need the parked one. A
  dependent change's branch starts from its dependency's, so it sees the
  code it depends on before that code lands; if the dependency's landing
  rebases, the dependent's rebase follows at its own landing. The owner
  first asked for one coder session per line; the evidence pass
  (2026-11-05) kept only the shared build, and decision A then brought
  back sharing in the bounded form above.
- **The orchestrator sets priority, in git** (`coding-loop/FR-055`).
  `priority:` already orders starts (`coding-loop/FR-016`) and is read
  from metadata on the base, so a change of order is a metadata commit,
  like an approval, with a trailer naming who set it. Alternative: a
  priority row in the loop's database (rejected: the base would then
  disagree with what the watch does, and `roadmap` would show the wrong
  order). The commit goes through the product's hooks like any other
  (`coding-loop/FR-055/S3`): a lane reported that a priority commit may
  meet a metadata guard, and the honest answer is a commit that passes
  the guards (it changes one line) or reports the guard's finding, never
  one that skips them.
- **The plan lands through the library, not the command**
  (`coding-loop/FR-027/S5`, debt register 44). The approve command
  refuses `GATEHOUSE_ACTOR=runner` so that no agent can reach it through
  a runner-shaped environment; the plan landing needs the same contract
  move and trailers. `keep-people-on-the-specs-and-agents-on-the-code`
  already shipped the library entry `Gatehouse.OpenSpec.Approve.approve/3`,
  which accepts a runner only with `by: {:rule, rule}`. The runner calls
  it, and the trailers are the library's (`Approved-By: runner`,
  `Approval-Rule:`, `Person:`), replacing the `Approved-By-Rule:` this
  draft named before, so one vocabulary reads every approval.
  Alternative: let the command accept a runner with a `--rule` flag
  (rejected: a flag is reachable from any shell an agent holds).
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
- **A plan run writes tasks the person would not.** Under `:auto` the
  person does not read the plan before work starts. The reviewer reads
  it against the approved specs, the contract may name nothing the
  proposal does not, each task needs a scenario and an oracle, and the
  person reviews the result (`review-and-land-a-finished-change`). A
  product that wants to read every plan sets `plan_approval: :human`.
- **A queued update arrives while a long task runs.** It waits for that
  task to close; `pause CHANGE` stops it sooner.
- **Estimates are the planner's guesses.** A planner that always writes
  just under the share passes the check and still overflows. The
  overflow counts per task kind (`coding-loop/FR-053`) show it, and the
  replan of an overflow corrects that task; a share that overflows often
  should come down.
- **A resumed planner carries a wrong plan forward.** The plan reviewer
  reads every revised plan under `:auto`, and past the soft share the
  planner starts fresh from its closing note.
- **A contract that omits a shape change lets two loops collide.** The
  finish's rebase and gate still catch a conflict.
- **A line's dependent waits on its dependency's landing.** A dependency
  that parks holds its dependents; independent changes of the line go on.

## Enforcement

The start rule is one function over the base's metadata, the locks and the
live loops, tested per scenario. The plan run's file limit is its check,
which the runner runs. Approval is refused to an agent
by the command and the status check (`verification/FR-1008`, `FR-1009`).
The plan's auto landing is a pure function over the reviewer's verdict,
the change requests, the plan's diff and the contract against the
proposal and specs; its trailers are checked by the same test.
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
- **A review of a draft's specs before a person approves them.**
  `coding-loop/FR-027` now reviews the plan after approval. A review of
  the specs alone before approval waits until change requests whose
  fault layer is Spec reach more than one in five changes.
- **Shared write locks for `critical` changes** (`critical_writers`, the
  former `FR-016/S4`) and the contract key `writes:`. One shape lock per
  resource is the collision the contracts can show today; build them
  when two `critical` loops writing one register collide at a landing.

## Open Questions

None.
