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
- **The coder's session is resumed inside a task, fresh across tasks.**
  Inside a task the repair resumes the session (`resumes_role_session` on,
  by default for the loop's coder), with the findings carried. A new task
  starts a fresh session, as `pawl` does for every iteration, so one task's
  wrong turn does not leak into the next.
- **The gate is a command, the check is one module.** The product's gate
  runs as its own OS process, so the loop cannot pass `Gates.run/2` an
  `on_result:` callback. `mix gatehouse.run GATE --base BASE --json` does
  it for the loop: `on_result:` prints each step's result as a JSON line
  with its findings and the step's fix (`Gatehouse.Finding` has no fix;
  the step has one). No step runs twice, as it would through
  `mix gatehouse.step`. `--base` comes from `verification/FR-1005`.
  A coder's work is uncommitted when the check runs, so `precommit`'s
  diff against `HEAD` sees it; after the finish's rebase the tree is
  clean and a diff-scoped gate would skip every step, so the finish runs
  `prepush`, which grades the whole tree, keeps its `_build/prepush.passed`
  ledger keyed by `Gates.tree_hash/1`, and holds `Gatehouse.HeavyRun`.
  A product names the gates in config; it writes no check module.
- **Settings are a `loop:` section.** `.gatehouse.exs` raises on an
  unknown top-level key, so the loop declares `loop:` as a
  `Gatehouse.Config.Section` under `extensions:`: `gate`, `finish_gate`,
  `finish`, `on_wait`, `limit_wait`, `review_rounds`, `finish_repairs`,
  `push`, `forbidden_env` and `models`. `Gatehouse.Config` raises when a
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
- **Everything of a run on one machine.** The loop, its worktrees, its
  database and its coder sit together, and a person drives them over SSH
  (`coding-loop/FR-008`). Alternative: the loop on the person's machine
  and the coder on a server. Rejected: the coder edits the worktree and
  the runner grades the same worktree, so either the worktree or the gate
  would run on two machines, with two copies of the branch and the hooks.
- **The loop is code; the person's chat is a dispatcher.** Scheduling,
  state, grading and bounds stay in the engine, because a model that
  holds them loses them when its context is compacted or its process
  ends, cannot replay why it skipped a task, and drifts over a long run.
  The person's agent chat drives the loop's commands through
  `mix lagrange.loop mcp` and helps read a failure; it starts nothing on
  its own. Alternative: the chat spawns and watches coder sessions
  itself. Rejected for those reasons; it stays fine for one-off parallel
  work outside the loop.
- **MCP over standard input and output.** The chat names a command such
  as `ssh server 'cd /srv/product && mix lagrange.loop mcp'`, so the
  server opens no port and the person's SSH key is the only credential.
  The answer tool is the person's act: a product's agent settings should
  not pre-approve it, so the chat asks before it answers. A coder cannot
  reach the server because `:delegated_cli` already starts every agent
  with `--strict-mcp-config` and only the servers its caller names
  (`cli/args.ex`); the loop names none (`coding-loop/FR-009/S2`).
- **A command, not a channel, tells the person.** `on_wait` is a shell
  command the product configures, fed JSON on standard input. A loop is a
  dev tool with no members, so the platform's member notifications have
  nobody to address; a command reaches a Telegram bot, a desktop
  notification or mail with the secret in the server's environment.
  Alternative: send through `lagrange_kernel` notifications. Rejected:
  it would need a person record in a dev database.
- **Pause is not stop.** `stop` ends the loop's process and leaves runs
  for `--from`; `pause` keeps the process and its place, so `resume`
  needs no run id. Both take effect between steps, for the reason `stop`
  does: a turn cut in half leaves a worktree no check graded.
- **Limits are the machine's, not a loop's.** A subscription belongs to
  the account the coder's CLI is signed in with, and every loop on the
  machine draws on it, so the turn limit and the token window live in the
  loop database, one row per machine. A limit is checked before a turn
  starts: the runner cannot stop a CLI turn halfway without losing it.
  Tokens come from `Cli.Events.extract_usage/1`, the harness's own count
  (`:self_reported`), because the subscription's own meter is not
  readable; the window is a guard set below the real limit, and the
  refusal below catches what it misses. An unset limit is shown as none,
  as `metering/FR-005` asks of a cap nobody enforces.
- **A spent subscription is a wait, not a failure.** Today `result_refusal/1`
  (`cli/events.ex:724`) reads a refusal only from `API Error: NNN`, so a
  usage-limit message with `is_error: true` and `subtype: "success"`
  classifies as `{:ok, :success}`, and the check that follows fails on
  an unchanged diff and spends a repair. `model-access/FR-066` reads it as
  `:quota` with the reset time in `retry_after_ms`, and the loop waits the
  whole machine, since every other turn would be refused the same way.
- **The loop's database is the one place a command is decided.** Several
  chats are several MCP servers over several SSH connections, all
  writing to one database. Each command takes the run's row lock, reads
  the state and acts or refuses, as `Lagrange.Engine.Cancellation`
  already does for two cancels (`cancellation.ex`). No chat holds state
  the loop needs; a chat that closes loses nothing.

- **The loop's state stays in Postgres.** The engine it runs on keeps runs,
  gates, asks and events in AshPostgres resources and schedules through
  Oban; the MCP server and the command line of one machine are separate
  processes deciding commands on the same rows (`coding-loop/FR-014`). An
  in-memory store dumped to disk would mean a second engine and a lock
  between processes. The cost is one local database per machine, which
  `mix lagrange.loop setup` creates.
- **A change the loop runs is never `in-progress` on the base.** Ticks and
  commits land on the run's branch; the base sees the change go from
  approved to archived in one fast-forward. What is running now is the
  loop's `status`, not a field a person or agent edits.
- **The reviewer is another session, not another pass of the coder.** It
  gets the specification and the diff, never the coder's reasoning, so it
  judges what was built against what was approved. For `critical` it runs
  on another model: two sessions of one model share blind spots.
- **The finish is the runner's, through the same gate.** Archive and lock
  are one commit; the rebase is graded again before the base moves, so a
  base that moved under the run never turns red. Push stays off unless the
  product turns it on, because publishing is outward-facing.
- **Archive is a runner step, not the reviewer's or a skill's.** Archiving
  is mechanical: `openspec archive` and the lock either pass or refuse. The
  reviewer stays read-only so it can only judge, and a skill would spend a
  session on a command. An agent is called only when the command refuses,
  as a repair run holding its error.
- **One merge lock per repository.** Streams run at once, but finishes
  reach the base one at a time, each rebased on the last one's result and
  graded again, so two green branches never make a red base. A conflict
  gets one repair run before it parks: most conflicts in generated files
  and lock files are mechanical.
- **The runner cleans up what it made.** It removes the worktree and branch
  when the base moves, and `gc` finds what a crash left. It reads its own
  run table, not branch names, so a person's branch is never removed.
- **A session is read through a digest.** A coder's raw stream is mostly
  tool output; a person or an agent looking for why a task stalled needs
  the failing call, its count and the denial, not the output. The digest
  is built from the stream the loop already reads, so no second log is
  kept.

## What moves from `pawl`

Ported: checks before the first paid turn (`coding-loop/FR-021`: refused
credentials in the environment, the validator, missing tools, a red base);
the pinned model and refused override (`FR-022`); the per-turn ledger
(`FR-022` run events); the report (`FR-024`); `@blocked` and `@fog` as an
ask (`FR-005`); the outcome names and stall rules (Reuse record); the
spend ceiling as the machine's limits (`FR-012`).

Not ported: the container and its egress measurement (the CLI tier's
confinement and the product's hooks hold the boundary); credential
rotation (the subscription is the person's, not a per-run key); `fleet`
(`start-a-loop-when-a-change-is-approved` and the machine's limits);
`operate` (`status`, `log` and the MCP server); skills installed into the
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
- `lagrange_model_access` `:delegated_cli` and its confinement, including
  `--strict-mcp-config`, which keeps the loop's server from its coders.
- Not `concurrent_run_cap` for the turn limit: it is a per-tenant column
  of `TenantAdmission`, and `Admission.occupy` skips the cap for a
  resuming run, so a repair would pass it. The loop counts its own turns.
- `Lagrange.ModelAccess.Backend.Refusal` with `:rate_limit`, `:quota` and
  `retry_after_ms`, already the shape of a provider's refusal.
- `Lagrange.Engine.Mcp`, the MCP protocol as one pure function, for
  `mix lagrange.loop mcp`; the loop's tools are declared as engine tools.
- `Gatehouse.Gates.run/2`'s `on_result:`, `Gates.tree_hash/1` and the
  `.passed` ledger; `gatehouse_openspec`'s tree; `testing/FR-1003`
  (`prepare-the-checkout-a-session-opens`) for preparing the worktree.
- From `pawl`: the outcome names behind exits 0, 10, 12, 13, 14, 16 and 20+,
  and the stall rules (no line moved; the same criterion failing three
  times).

## Risks / Trade-offs

- **A database on the developer's machine.** The engine stores runs in
  Postgres; the loop needs one, apart from the product's. One per machine
  keeps that to a single setup.
- **Resuming a session carries a wrong turn forward** inside a task. The
  bound limits it, and parking hands it to a person.
- **Moving on past a parked task** may waste a run on a task that needed
  it. The cost is one failed check per dependent task.
- **A chat answers an ask the person did not give.** The answer tool is
  not pre-approved, so the person sees each answer before it goes; the
  answer is a run event with the words sent, and `log` shows it.
- **The usage-limit message is the harness's wording, not an API.** A new
  harness version may change it, and the turn would read as a success
  again. The fixture is recorded from a real run, and a result with
  `is_error: true` that matches nothing is a run event the person sees.
- **The token window is an estimate.** The harness's count is not the
  subscription's meter; a window set too high meets the refusal, which
  still pauses the machine correctly, only later.
- **A server holds the product's code and the agent's credentials.** The
  product's own rules decide what may be on it; the loop adds no copy of
  either to the person's machine.

## Enforcement

The loop's flow is an engine flow, so the runner, not the coder, runs the
check, holds the bound and opens the gate; the coder has no tool that
reaches them. The tier is checked at start (`coding-loop/FR-007/S2`). The MCP server
calls the same functions as the command line, so it can do nothing the
command line cannot; the coder's lack of it is checked by
`coding-loop/FR-009/S2`. The
gaming checks are `gatehouse` steps the configured gate runs with
`GATEHOUSE_ACTOR=agent` set by the runner. A test per scenario runs the
loop over a fixture repository with a scripted CLI in place of the agent.

## Open Questions

None.
