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
  `Gatehouse.Config.Section` under `extensions:`: `gate`, `finish_gate`,
  `forbidden_env` and `models` here, and the keys later drafts add.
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

## Risks / Trade-offs

- **A database on the developer's machine.** The engine stores runs in
  Postgres; the loop needs one, apart from the product's. One per machine
  keeps that to a single setup.
- **Resuming a session carries a wrong turn forward** inside a task. The
  bound limits it, and parking hands it to a person.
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
