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
  starts a fresh session, so one task's wrong turn does not leak into the
  next. The owner's review (2026-11-05) first asked for one session per
  change, forked on a park and refreshed past a share of the window
  (`fresh_after`), to keep the prompt cache; its evidence pass replaced
  that with this rule, for two reasons. Long contexts degrade and
  repeated debugging in one context decays (Debugging Decay Index,
  arXiv 2506.18403; Anthropic, "Effective context engineering",
  2025-09-29), so a per-change session gets worse as the change grows.
  And the cache does not need the session: a prefix that is byte-identical
  per role (system prompt, tools, model) is cached across fresh sessions
  as well as across resumed ones (Claude Code prompt-caching and costs
  docs, accessed 2026-11-05). Resuming is kept where it carries a
  correction: the repair rounds and the answer to a parked task.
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
  present when the worktree holds `.claude/skills/<name>/SKILL.md`;
  without one the loop falls back to its built-in prompt and says so
  in `log`, so a product with no OpenSpec skills still runs. A skill
  that commits or ticks by itself changes nothing the runner relies on:
  the check grades the diff against the base (`coding-loop/FR-003`), and
  the loop's task commit holds whatever the skill left uncommitted. The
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
  `finish_gate`, `repairs`, `forbidden_env`, `models` (`coder:` and
  `fallback:`) and `skills` (`code:`) here, and the keys later drafts add.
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
| reviewer (`review-and-land-a-finished-change`) | a read-only second model finds what the gates miss | see that draft |

`status` names a tripped rule (`coding-loop/FR-034/S2`); removing a step
is a person's change to the loop. Every rule is checked again on a model
upgrade, since a stronger model moves each figure.

## Deferred

- **One session per change, the fork on a park, and `fresh_after`.**
  Replaced by a fresh session per task with a loop-built handoff (see
  Decisions). Build again only if the figures show the handoff costs more
  cache-creation tokens per task than a resumed session would save, with
  first-pass rates no worse.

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

## Enforcement

The loop's flow is an engine flow, so the runner, not the coder, runs the
check, holds the bound and opens the gate; the coder has no tool that
reaches them. The tier is checked at start (`coding-loop/FR-007/S2`).
The gaming checks are `gatehouse` steps the configured gate runs with
`GATEHOUSE_ACTOR=agent` set by the runner. A test per scenario runs the
loop over a fixture repository with a scripted CLI in place of the agent.

## Open Questions

None.
