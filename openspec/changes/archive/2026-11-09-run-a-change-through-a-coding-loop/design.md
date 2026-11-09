## Context

`pawl` grades in bash: it picks a task, runs a fresh agent in a worktree,
runs the gate table after the agent exits and maps the result to an exit
code. The engine grades the same way in Elixir for axonn's build pipeline:
a coder step, a check the runner judges, a bound on repairs, escalation
and gates that wait on a person. This change puts a product's repository
and its OpenSpec change under the engine, and moves the four grading rules
`pawl` keeps in bash to `gatehouse` (`grade-what-an-agent-changed`).

## Decisions

- **One run per task.** The engine allows one open gate per run
  (`gate.ex:50-52`), and a parked task must not stop the next one. A run per
  task makes a parked task a parked run, and siblings go on unchanged.
  Alternative: one run per change with several open gates. That changes a
  core engine rule for one consumer, so it is rejected.
- **One worktree per change, shared by its task runs in order.** Tasks of a
  change build on each other; the loop runs them one after another on the
  change's branch and commits each passing task. Two changes run side by
  side in two worktrees.
- **A parked task does not hold the next.** The loop moves on to the next
  open task. If that task fails because of the parked one, it fails its own
  check and parks too, and the run's outcome says both wait on a person.
- **A coder session runs a bounded batch of tasks, not one task**
  (`coding-loop/FR-051`, `coding-loop/FR-052`). The owner's decision
  (2026-11-05): "one session per task is wrong and wasteful"; batch
  tasks by blast radius so batches do not overlap, and let one agent do
  several tasks, even from several changes, when that is sensible. The
  evidence is the measured cost of a fresh session: over the 40 lane
  sessions of 2026-11-05 that made an edit, a session's context grew by a
  median of about 98 thousand tokens past the shared prefix before its
  first edit, about 11 KB of it rules read through tool calls, and took a
  median of 11 minutes to get there (MEASURED 2026-11-06,
  `docs/agents/measurements.md`). The cached
  prefix (system prompt, tools, `CLAUDE.md`) is shared across fresh
  sessions, but the rules, skills and code a session reads through tool
  calls are not: they sit after the prompt, which differs per task, so
  every fresh session pays them again at the cache-write price. A batch
  pays them once. The runner, not the model, forms the batch: tasks in
  run order whose write sets overlap or whose apps the batch already
  holds, on one model entry, inside one line's changes, up to
  `batch_tasks`. It never reorders tasks, so the dependency order of
  `tasks.md` and of a line holds.
- **Per-task granularity stays with the runner.** A batch is one session,
  not one task: each task is still one engine run with its own check,
  commit, tick and closing note (`coding-loop/FR-033/S5`). The engine's
  `resumes_role_session` resumes a role's session only inside a run
  (`roles/model.ex:455`), so the loop's coder role passes the batch's
  session as the launch option `resume_session_id:`, which wins over the
  stage's own (`roles/base.ex:69`); no engine rule changes. A failed
  check still goes back to the same session (`coding-loop/FR-004`), which
  is now the batch's session. A task boundary is where the runner acts:
  it grades, commits, ticks, decides whether to rotate, and for a line
  switches the worktree's branch and tells the session.
- **The session rotates at a task boundary** (`coding-loop/FR-052`):
  the peak context plus the next task's estimate passes
  `session_tokens`; the batch ends (cap, no overlap, another model
  entry, a change outside the line); a task parks; the restart ran; or a
  task overflowed. The only cut inside a task is the hard limit of
  `coding-loop/FR-053`, and even that keeps the tree. A parked task keeps
  its session for the answer (`coding-loop/FR-005`), so the next task
  cannot share it.
- **The budget is the context a session holds, 220000 tokens by
  default.** The owner's decision (2026-11-05): `session_tokens` is the
  peak of input, cache-creation and cache-read tokens of one model call,
  which is what the model holds, read from the agent CLI's stream per
  call; tokens billed across the session would grow with every turn and
  say nothing about what the model is reading. 220000 fits the 1M-token
  windows of the current coder models with room, and leaves a 200000
  window short by design: config load refuses a budget larger than the
  pinned model's window less its output reserve, naming both figures,
  so a product on a smaller window sets a smaller budget instead of
  meeting the harness's own compaction mid-task. With a ramp-up of about
  98000 tokens (the same measurement) and tasks capped at a quarter of the
  budget by the planner (`coding-loop/FR-017`), a session holds the
  ramp-up and two full-size tasks, and more of the usual smaller ones;
  `batch_tasks: 6` caps the count so a wrong turn carried
  forward stays bounded even when tasks are tiny. Both are guesses the
  figures of `coding-loop/FR-034` test.
- **Everyone knows the budget.** The planner writes `{tokens: N}` on each
  task and splits a task above a quarter of the budget
  (`coding-loop/FR-017`); the coder's prompts state the budget and what
  is left at each task boundary, so it can prefer a narrow read to a
  whole-file dump when little is left; the orchestrator sees each live
  session's peak and budget in `status`. The estimate sits on the task's
  line in the `{key: value}` form `tasks.md` already uses for
  `{operator: ...}`, so no new file and no dialect key.
- **No summaries between tasks.** The owner's decision (2026-11-05): a
  rotation hands over through the loop-built handoff of
  `coding-loop/FR-033` (files and git) plus the closing note; no model
  summarises a transcript, and the loop never sends a compaction. A
  summary written after the fact loses the detail it judged unimportant,
  costs a model turn, and compounds drift when summaries are summarised
  again; the closing note is the summary the coder writes while it still
  knows what matters, validated against a schema. The agent CLI's own
  compaction is tolerated only as the last fallback inside one task, and
  is counted as an overflow (`compacted`); with the soft limit below and
  a budget refused when it does not fit the window, it should be rare,
  and `status` shows how rare.
- **An overflow never loses work** (`coding-loop/FR-053`, the owner's
  refinement of 2026-11-05). Two limits: at `soft_share` of the budget
  (default 0.8) the runner tells the coder to reach a stable point now
  and write a `partial` closing note (done, not done, learned, next
  step, the stable files, the rest's estimate); at the budget itself the
  runner stops the session. 0.8 leaves 44000 tokens of a 220000 budget
  for finishing one edit and writing the note, about two tool turns on
  a large file plus the note with room, while still using four fifths
  of the window for work; the outcome figures say whether to move it.
  The message arrives at the coder's next tool result through a
  `PostToolUse` hook the loop adds in its own settings layer beside the
  product's (`additionalContext`), since a `claude -p` turn takes no
  new prompt while it runs; the hook reads the session's figure from the
  runner, so the coder cannot raise its own limit. Whatever happens,
  the diff is kept under a ref of the run that the loop never deletes,
  and a stable part that passes the check alone is committed as a
  ticked subtask, so later outcomes start from saved work.
- **Two harness facts are recorded before they are trusted** (debt 69 of
  the 2026-11-05 register, task 2.7). The budget rests on per-call usage
  in the `stream-json` events, and the stable point rests on a
  `PostToolUse` hook's `additionalContext` reaching a running
  `claude -p` turn. Neither was checked against the real CLI when this
  design was written; a scripted CLI would only repeat the assumption.
  So task 2.7 records short real sessions, keeps them as fixtures that
  name the CLI version, and `coding-loop/FR-052/S4` and
  `coding-loop/FR-053/S7` read them. The fallback channel is the hook's
  `decision: "block"` with the message as `reason`, which Claude Code
  feeds back to the model as the tool step's outcome; it is chosen only
  when the recording shows `additionalContext` did not reach the model.
  Rejected: a setting that lets a product pick the channel, since a
  product cannot know which one its CLI honours any better than the
  recording does. When neither channel reaches the model, the soft limit
  falls back to the hard stop of `coding-loop/FR-053/S5`, which keeps the
  work, and the task records the finding as an SCR against FR-053.
- **The recordings keep `additionalContext`** (task 2.7, recorded
  2026-11-06 on Claude Code 2.1.280 and `claude-opus-5-5`). In all three
  recordings the model named the hook's marker through both channels, so
  the hook stays on `additionalContext` and `block` stays the recorded
  fallback. Per-call context grows with each call (27670, 54515, 54712)
  while the `result` event sums 136897, so the peak is read per call as
  designed. No session peaks before its last call without a compaction,
  and both channels reach the model, so the GIVENs of
  `coding-loop/FR-052/S4` and `coding-loop/FR-053/S7` could not be recorded
  as written; SCR-003 (accepted 2026-11-06) put the recorded text in. The
  recordings live in `test/fixtures/loop/streams/` with the CLI version;
  `record.sh` scrubs local paths, account connectors and rate-limit
  events, and the child CLI inherits the person's environment: a
  `CLAUDE_CONFIG_DIR` that names a config without a sign-in fails the
  run with the sign-in hint rather than being replaced, since the loop
  cannot know which account the person meant.
- **The ramp-up figures get a measurement entry** (task 2.8). The
  21-lane figures above are cited as measured but had no entry in
  `docs/agents/measurements.md`; task 2.8 re-derives them with a stated
  counting rule (up to the first edit tool call) and writes the entry,
  and the figures here follow the entry when they differ.
- **Three named outcomes, chosen by rule or by a reader with a reason.**
  `continue` (a fresh session with the handoff, the kept diff and the
  partial note) is the default when the rest fits a new session and the
  kept tree is green or within the repair bound; `split` (the planner
  splits the rest around what is done) is the default when the rest
  does not fit, because a retry of the same size meets the same
  overflow; `rewrite` (revert the task's subtasks and redo with the
  notes) is never a default: a planner or reviewer chooses it with a
  stated reason (a wrong approach, a broadly failing diff, or redoing
  cheaper than repairing), and the kept ref makes it reversible. In this
  change alone a `split` or an undecided case parks with an ask; with
  the watch, `coding-loop/FR-042` turns that park into a plan run whose
  planner splits or chooses `rewrite`, and the plan's reviewer
  (`coding-loop/FR-027`) judges it. An overflowed task skips the repair
  ladder until its outcome is decided, so a repair round is never spent
  on a context that is already full. `status` counts the outcomes per
  task kind with the tokens kept and spent, which is how the defaults
  get tuned.
- **The trade-off, stated.** A growing context makes each turn dearer:
  every call reads the whole context, at the cache-read price when the
  prefix is warm (a tenth of input) and at the cache-write price when the
  cache has expired. A session at 150000 tokens pays about 15000
  input-token equivalents per call where a fresh one at 30000 pays 3000,
  so a long task late in a batch can cost more than the ramp-up the
  batch saved. Long contexts also read worse (Anthropic, "Effective
  context engineering", 2025-09-29; Debugging Decay Index, arXiv
  2506.18403), and a wrong turn early in a batch can bias later tasks.
  Hence bounded batches, rotation on a budget well inside the window,
  write-set overlap so a session's context stays relevant to the next
  task, and a removal rule: `status` compares one-task and multi-task
  sessions on tokens per closed task and first-pass share, and names
  "batching does not pay" when batches lose (`coding-loop/FR-034/S5`);
  `batch_tasks: 1` restores a session per task without code changes.
- **Rejected alternatives.** One session per task (the earlier rule):
  pays the ramp-up on every task, the measured waste the owner named.
  One session per change, kept until the window fills: grows the context
  far past the point where it reads well, and holds unrelated tasks of a
  coupled change in one context. Summarising a session at rotation
  (`/compact` or a model-written summary): rejected above. A batch chosen
  by the model: the runner already has the contracts and the task text,
  and a deterministic batch is testable and replayable. Reordering tasks
  to make bigger batches: breaks the dependency order `tasks.md` states.
- **A model per role and blast radius** (`coding-loop/FR-022`). The
  owner's decision (2026-11-05): the product may map blast radius to a
  model per role, a cheaper model for `contained` work and a stronger one
  for `critical`, inside the pins of `coding-loop/FR-022`. Each of
  `coder:`, `planner:`, `reviewer:` and `fallback:` takes one entry or
  one per radius; the radius names are the dialect's own (`contained`,
  `coupled`, `critical`; the owner's "ordinary" is `coupled`). The
  independence rule of the reviewer is checked per radius at config
  load. `status` reports cost, first-pass share, repairs and reviewer
  findings per tier (`coding-loop/FR-034/S4`), so a tier is moved by its
  figures, not by taste. Weekly subscription pacing is another draft's.
- **State lives in files and git; the loop writes the handoff.** A new
  task's first prompt is built by the loop, not summarised by a model:
  the change's files, `git log` of the branch since the base, ticked and
  open tasks, the findings of a check run on the current tree before the
  first turn, and the previous task's closing note (`coding-loop/FR-033`).
  This is the shape Anthropic's harness notes recommend for long-running
  agents (a progress file and git history read at the start of each
  session, a check of the current state before new work: "Effective
  harnesses for long-running agents", 2025-11-26; "Harness design for
  long-running apps", 2026-03-24). The note is the session's final JSON
  answer (`--json-schema`, `structured_output` on the `result` event,
  `cli/args.ex:306`), so the loop validates it and no agent needs a tool
  to hand it back. The invocation stays `--output-format stream-json`,
  which carries the same `result`, because the run events and the digest
  read the stream.
- **The product's own skill, not a prompt assembled in Lagrange.** The
  owner's decision (2026-11-05): the coder runs the skill the product's
  people run for the same step, `openspec-apply-change` with the change
  and the task number by default (`loop: [skills: [code:]]` names
  another), under the product's `CLAUDE.md`, hooks and settings. The
  skill holds the product's way of working (where change requests go,
  which gates to run while iterating, which paths are closed), and
  people tune it in their own sessions; a second prompt kept in
  Lagrange would restate it and drift. The loop adds only what the skill
  cannot know: the handoff (`coding-loop/FR-033`) after the invocation.
  It uses Claude Code's own facilities for this: a skill invoked by
  name in `claude -p`, `--resume` for repairs, `stream-json` for the
  events, and the product's hooks and MCP settings as the session loads
  them. There is no agent protocol of Lagrange's own. A skill counts as
  present when the worktree holds `.claude/skills/<name>/SKILL.md` or a
  plugin the worktree's project settings enable provides it, and a
  plugin's skill is invoked by its plugin-qualified name (SCR-001,
  owner, 2026-11-05); without either the loop falls back to its built-in prompt and says so
  in `log`, so a product with no OpenSpec skills still runs. A skill
  that commits or ticks by itself changes nothing the runner relies on:
  the check grades the diff against the base (`coding-loop/FR-003`), and
  the loop's task commit holds whatever the skill left uncommitted. The
  prompt's fixed text still tells the coder that the runner commits, and
  that a git command names the worktree with one `-C` and its absolute
  path, so a hook keyed on a session's working directory never acts on
  another checkout (the 2026-11-05 lanes met a `PreToolUse` hook that
  ran another repository's precommit for a bare `cd` and `git commit`).
- **The loop's sessions and commits skip the background gate.**
  `testing/FR-1033` (`hand-back-a-lane-after-a-trial-merge`) runs the
  commit gate in the background on every commit unless `GATEHOUSE_LOOP`
  is set, because the loop grades each task itself. The runner sets
  `GATEHOUSE_LOOP` in every agent session's environment, beside
  `GATEHOUSE_ACTOR=agent`, and on its own commits, beside
  `GATEHOUSE_ACTOR=runner` (`coding-loop/FR-007/S3`). The pre-commit
  guards (`readonly`, `test_integrity`, contract) still run, so the
  variable skips no guard, only a second run of a gate the loop already
  ran. The
  skill is invoked in the prompt, not the system prompt, so the prefix
  per role stays byte-identical (`coding-loop/FR-033/S4`).
- **The ladder before a person.** Repairs resume the coder's session up
  to `repairs` (default 2), since feedback-driven repair gains little past
  two or three rounds (FeedbackEval, arXiv 2504.06939; Debugging Decay
  Index). Then one restart: a fresh session on `models: [fallback:]` with
  a failure summary, not the transcript, so the second model does not
  inherit the first one's framing. Then a change request or a park. The
  CLI's own `--fallback-model` switches only on an overloaded or missing
  model, so the loop does this itself. In the engine the restart is a
  second coder step with the same prompt prefix and tools and the
  fallback model, which therefore starts with no session to resume
  (`resumes_role_session` is per role, `role_options.ex:89`); the gate
  check's `send_back:` reads the run's repair count and answers the
  restart step once the repairs are spent (`checks.ex:340-341`). A spent
  restart parks (`engine/FR-561`). Assumption encoded: a second model
  fixes what the first could not often enough to pay for a turn; the
  removal rule below tests it.
- **A parked task leaves a clean tip.** The task's uncommitted diff is
  kept under `refs/loop/<run>/<task>` and the worktree reset to the
  branch tip, so the next task's start check grades its own tree; the
  answer restores the diff before the parked session resumes. Without it,
  the next task's first check would carry the parked task's red diff.
- **Cache discipline per role.** A role has one model, one tool set and
  one system prompt, byte-identical across sessions
  (`coding-loop/FR-033/S4`); a session never changes model. Each session
  carries `--max-turns` and `--max-budget-usd` (`cli.ex:46`) set with
  headroom in the role's model entry, and a session that hits either ends
  as a failed check. When the task's last check ran longer than five
  minutes, the resumed session gets `CLAUDE_CODE_PROMPT_CACHE_TTL=1h`, so
  a repair after a long gate run still reads the cache. The loop does not
  pass `--bare`: it skips hooks, and the product's hooks are part of the
  boundary (`coding-loop/FR-007/S1`).
- **The gate is a command, the check is one module.** The product's gate
  runs as its own OS process, so the loop cannot pass `Gates.run/2` an
  `on_result:` callback. `mix gatehouse.run GATE --base BASE --json` does
  it for the loop: `on_result:` prints each step's result as a JSON line
  with its findings and the step's fix (`Gatehouse.Finding` has no fix;
  the step has one). No step runs twice, as it would through
  `mix gatehouse.step`. `--base` and `--json` come from
  `verification/FR-1005`.
  A coder's work is uncommitted when the check runs, so `precommit`'s
  diff against `HEAD` sees it. A clean tree, such as the base head
  graded before the first turn, would skip every step of a diff-scoped
  gate, so the finish gate is `prepush`, which grades the whole tree,
  keeps its `_build/prepush.passed` ledger keyed by `Gates.tree_hash/1`,
  and holds `Gatehouse.HeavyRun`. A product names the gates in config;
  it writes no check module.
- **Settings are a `loop:` section.** `.gatehouse.exs` raises on an
  unknown top-level key, so the loop declares `loop:` as a
  `Gatehouse.Config.Section` under `extensions:`: `gate`,
  `finish_gate`, `repairs`, `forbidden_env`, `models` (`coder:`,
  `planner:`, `reviewer:` and `fallback:`, each one entry or one per
  radius), `skills` (`code:`), `batch_tasks`, `session_tokens` and
  `soft_share` here, and the keys later drafts add.
  `Gatehouse.Config` raises when a
  listed extension is not loaded, and CI runs the gates with
  `MIX_ENV=test`, so the package is `only: [:dev, :test]`, not `:dev`.
- **A change request is an OpenSpec file, the ask points at it.** The coder
  writes it where the product's dialect keeps them (`scr/` in the change, or
  a question under `openspec/questions/`). The ask carries its path; the
  answer resumes the coder with the person's words and the file.
- **The base is the product's configured base.** The branch is cut from,
  and graded against, the ref `verification/FR-1003` resolves. A product
  whose people merge into `develop` gets loop branches from `develop`
  without a flag; `--base` overrides it for one run.
- **Scope creep is the gate's.** `pawl`'s exit 13 becomes whatever the
  product's gate already grades: `mix gatehouse.surface` for new public
  surface and the contract grader's creep exit (`verification/FR-992`). A
  creep finding is a blocking finding like any other; the loop adds no
  oracle of its own. Assumption: no product needs a creep rule its gate
  cannot express.
- **No task dependencies.** A task does not declare the task it needs. The
  loop runs open tasks in order and lets a dependent task fail its own
  check and park (see above). Declaring dependencies would add a field to
  every product's `tasks.md` for a cost of one failed check.
- **One loop database per machine.** The engine's runs live in one local
  Postgres database the loop creates, keyed by repository root and change,
  so two products on one machine share it without seeing each other's
  runs in `status`. Alternative: one per product. It would need a database
  per checkout and gains no isolation a key does not give on one machine.
- **The agent CLI, on the loop's machine.** The coder runs through
  `lagrange_model_access`'s `:delegated_cli` with the worktree as its
  working directory. "Local" means local to the loop, not to the person:
  the loop may run on a server. `:delegated_cli` loads no settings today
  (`--setting-sources ""`, `cli/args.ex`), so the product's hooks would
  not apply; the loop passes a new `:setting_sources` option with
  `project`, and every other caller keeps the empty default.
- **The loop's state stays in Postgres.** The engine it runs on keeps runs,
  gates, asks and events in AshPostgres resources and schedules through
  Oban; the command line and, later, the MCP server of one machine are
  separate processes acting on the same rows. An
  in-memory store dumped to disk would mean a second engine and a lock
  between processes. The cost is one local database per machine, which
  `mix lagrange.loop setup` creates.

## What moves from `pawl`

Ported here: checks before the first paid turn (`coding-loop/FR-021`:
refused credentials in the environment, the validator, missing tools, a
red base); the pinned model and refused override (`FR-022`); the
per-turn ledger (`FR-022` run events); `@blocked` and `@fog` as an ask
(`FR-005`); the outcome names and stall rules (Reuse record). Ported by
later drafts: the report (`read-a-loops-sessions-and-report`) and the
spend ceiling as the machine's limits
(`drive-a-loop-from-a-chat-within-limits`).

Not ported: the container and its egress measurement (the CLI tier's
confinement and the product's hooks hold the boundary); credential
rotation (the subscription is the person's, not a per-run key); `fleet`
(`start-a-loop-when-a-change-is-approved` and the machine's limits);
`operate` (`status`, `log` and, later, the MCP server); skills installed into the
product (`init`/`update`: the product's agent settings are its own); the
frozen `.loop/` directory (the loop's settings live in `.gatehouse.exs`).

## Reuse record

- `Lagrange.Engine.Flow`, `Lagrange.Engine.Check`, `resumes_role_session`,
  `Lagrange.Engine.Escalation`, gates and asks, the run feed.
- Gate kinds with `expires?: false` (`pipeline/dsl/extension.ex:324`) for
  the loop's asks, instead of a new expiry option.
- `Flow.status/2` and `Flow.runs_for/2` from
  `split-the-flow-runtime-from-agent-words` for `status` and `log`; this is
  why the change depends on it.
- `lagrange_model_access` `:delegated_cli` and its confinement.
- `engine/FR-561` (`park-a-flow-on-a-spent-bound`) for a task past its
  bound.
- `Gatehouse.Gates.run/2`'s `on_result:`, `Gates.tree_hash/1` and the
  `.passed` ledger; `gatehouse_openspec`'s tree; `testing/FR-1003`
  (`prepare-the-checkout-a-session-opens`) for preparing the worktree.
- From `pawl`: the outcome names behind exits 0, 10, 12, 13, 14, 16 and 20+,
  and the stall rules (no line moved; the same criterion failing three
  times).

## Metrics and removal rules

Each turn's run event carries input, cache-read and output tokens, the
harness's `total_cost_usd`, wall time and tool calls
(`coding-loop/FR-022`); each task's events say how many repair rounds ran,
whether the restart ran and whether its first check passed. `status`
shows tokens per closed task and the figures over the last 20 closed
tasks (`coding-loop/FR-034`). Each role names the assumption it encodes,
and the figures say when it stopped holding:

| Step | Assumption | Removal rule (last 20 closed tasks) |
|---|---|---|
| repair | the same coder fixes its findings within `repairs` rounds | none: it is the core; tune `repairs` from the rounds per task |
| restart | a second model fixes what the first could not | under 20% of restarts converge: go straight to a change request or a park, and drop the restart |
| batch | a session that already holds the rules and code does the next overlapping task for less than a fresh one | with at least five sessions of each kind, multi-task sessions cost more tokens per closed task than one-task sessions, or pass the first check more than 10 points less often: "batching does not pay"; lower `batch_tasks` or `session_tokens`, down to `batch_tasks: 1` |
| soft limit | a coder told to stop at a stable point keeps work a hard stop would leave broken | `continue` outcomes whose next session passes its first check stay under half: raise `soft_share`'s margin (lower the share) |
| model tier | a cheaper model is good enough for `contained` work | its first-pass share is more than 15 points under the `coupled` tier's, or its cost per closed task is not lower: map `contained` to the stronger model |
| reviewer (`review-and-land-a-finished-change`) | a read-only second model finds what the gates miss | see that draft |

`status` names a tripped rule (`coding-loop/FR-034/S2`); removing a step
is a person's change to the loop. Every rule is checked again on a model
upgrade, since a stronger model moves each figure.

## Deferred

- **One session per change, the fork on a park, and `fresh_after`.**
  Replaced by bounded batches with a loop-built handoff at each rotation
  (see Decisions). A session never outlives its budget, and a park ends
  its batch instead of forking it.
- **Weekly subscription pacing and real-time tuning of the batch
  settings.** Another draft's; this one records the figures they need.

## Risks / Trade-offs

- **A database on the developer's machine.** The engine stores runs in
  Postgres; the loop needs one, apart from the product's. One per machine
  keeps that to a single setup.
- **Resuming a session carries a wrong turn forward** inside a task. The
  bound limits it, the restart starts clean, and parking hands it to a
  person.
- **A handoff can miss what a transcript held.** What the coder knew and
  did not write in its closing note or a commit is lost at the task
  boundary. The start check catches a broken tree, and the note's schema
  asks for what is fragile.
- **Moving on past a parked task** may waste a run on a task that needed
  it. The cost is one failed check per dependent task.
- **A batch carries a wrong turn forward.** A session that misread the
  contract on one task may repeat the mistake on the next. The gate
  grades every task on its own, the cap and the budget bound how far it
  travels, and `status` compares first-pass shares of batched and
  single sessions.
- **A session that switches branches in a line holds stale code.** After
  the worktree moves from C's branch to D's, the session remembers C's
  edits that D's tree lacks. The switch prompt names the files that
  differ, and a stale reference fails D's check like any other mistake.
- **The write set is read from text.** A task that names no path and no
  scenario joins any batch. The cost is a session whose context is less
  relevant to that task, which the budget bounds.

## Enforcement

The loop's flow is an engine flow, so the runner, not the coder, runs the
check, holds the bound and opens the gate; the coder has no tool that
reaches them. The tier is checked at start (`coding-loop/FR-007/S2`).
The gaming checks are `gatehouse` steps the configured gate runs with
`GATEHOUSE_ACTOR=agent` set by the runner. A test per scenario runs the
loop over a fixture repository with a scripted CLI in place of the agent.

## Open Questions

None.
