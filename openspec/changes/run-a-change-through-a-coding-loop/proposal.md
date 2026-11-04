## Why

Products on Lagrange are built by agents working through OpenSpec changes,
and the loop that runs them unattended is `pawl`, a bash tool outside the
platform. Its unattended runs on RESHER found two failures of shape, not of
detail:

- **A coder that meets a wrong contract loses its work.** Each iteration is
  a fresh `claude -p` with no resumed session (`pawl` `lib/main.sh:91-95`),
  and the next one gets 40 lines of gate output (`lib/main.sh:173`). Every
  way the coder can say "the contract is wrong" ends the run: a change
  request (exit 10), an edit to the contract (11), a rewritten test (16) or
  the same failure three times (12). A rerun starts from the caller's
  `HEAD`. What the owner asked for is to pass the correction to the same
  coder.
- **An escalation ends the whole change.** Exit 10 ends the change's run,
  with every independent task after the escalated one (`lib/main.sh:138`).
  The fleet does not park the change: it spawns it again from `HEAD`
  without the change request, and spends the budget again
  (`libexec/fleet.sh:550, 580, 625`).

The engine already holds most of what these need: checks the runner judges
with only `carried/1` reaching the agent (`check.ex:27`), send-back to
any step (`checks.ex:340-343`), resuming the same role's session
(`resumes_role_session`, `role_options.ex:89`), escalation that keeps the
run alive (`escalation.ex:112-128`), a gate that parks only its own run
(`pause.ex:10-15`), gate kinds that never expire (`expires?: false`,
`pipeline/dsl/extension.ex:324`), confinement and the run feed. What it
lacks is the part that knows a product's repository: a worktree per change,
a run per task from `tasks.md`, and gates from `.gatehouse.exs`. One engine
default also ends a run where a coding loop must park it: a spent
verification bound is terminal (`declaration.ex:114`).

RESHER's owner asked on 2026-11-04 that the loop be a Lagrange library for
products on the platform, not a tool for every stack, and that it run only
through the agent CLI. The same day the owner asked that it run on a server
too, driven from the owner's own machine and from the owner's agent chat,
and that the owner's chats be able to pause and limit the loop so its
coders stay within the owner's agent subscription.

## What Changes

- **A new package, `lagrange_loop`** (`only: [:dev, :test]`), with
  `mix lagrange.loop run --change ID`, `status`, `answer` and `log`. It
  starts the engine on the machine that holds the checkout, the
  developer's or a server, against one loop database per machine, with runs keyed by repository and change; it is never part
  of a product's release. Its settings are a `loop:` section of
  `.gatehouse.exs`, declared as a `Gatehouse.Config.Section` under
  `extensions:`; `only: [:dev, :test]` keeps the section loaded when CI
  runs the gates with `MIX_ENV=test`.
- **A run per task, a worktree per change.** The change gets a worktree and
  a branch `loop/<change>/<run>` from the product's configured base
  (`verification/FR-1003`: `base:`, then `GATEHOUSE_BASE_REF`, then
  `main`), prepared as a session
  prepares its checkout (`testing/FR-1003`). Each open task of `tasks.md`
  that waits on no one is one engine run with one coder step.
- **The runner grades.** After the coder's turn the run's check runs
  `mix gatehouse.run precommit --base BASE --json` with
  `GATEHOUSE_ACTOR=agent` and the checks of `grade-what-an-agent-changed`,
  which also adds `--base` (`verification/FR-1005`); `--json` is new
  here. The coder sees only the findings: file, line, message and the
  step's fix.
- **A failed check goes back to the same coder.** The repair resumes the
  coder's session with the findings and the coder's own last answer. Past
  the bound the task parks with an ask to a person; the run is not failed.
- **A disputed contract parks a task, not the change.** The coder files a
  change request; the task waits with an ask, and the loop goes on with the
  next open task. A person answers with `mix lagrange.loop answer`,
  optionally after fixing the contract on the run's branch, and the same
  coder session resumes with the answer.
- **Every run ends with a named outcome**: converged, waiting on a person,
  stalled, refused for gaming, or harness fault. Each step and
  verdict is a run event; `log` prints them and the run feed shows them.
- **The coder runs through the agent CLI on the loop's machine** in the
  worktree, with the product's project settings loaded, so its agent
  settings and hooks apply there.
- **A person drives the loop from elsewhere.** `run --detach` outlives
  the SSH connection that started it, and `stop` ends it between steps.
  `mix lagrange.loop mcp` serves the loop's commands over MCP on standard
  input and output, so a person's agent chat drives it through SSH; a
  coder's session never reaches it. A run that starts waiting on a person
  runs the product's `on_wait` command, so the person hears of it
  without watching.
- **The loop stays within a subscription.** `pause` and `resume` hold a
  loop between steps without ending it. `limits` sets how many coder
  turns run at once on the machine and how many tokens they may spend in
  a rolling window; a limit holds the next turn, never the current one. A
  turn the subscription refuses pauses every loop on the machine until
  the reset time and spends no repair, and `:delegated_cli` learns to read
  the harness's usage-limit message as that refusal. Several chats may
  drive one loop at once: the loop's database decides each command, so a
  second answer to an ask is refused, not applied.
- **The loop finishes a change itself.** After the last task a reviewing
  agent, in a fresh session that cannot write and on another model for a
  `critical` change, judges the whole diff against the proposal,
  specifications and contract; its findings go back to a coder as a
  repair. Then the runner runs the radius's finish commands (a mutation
  run for `critical`), archives the change with its lock, rebases, runs
  `prepush` on the whole tree and fast-forwards the base.
  A conflict parks the change with an ask. It pushes only when the
  product says so. No person reads the code
  (`keep-people-on-the-specs-and-agents-on-the-code`).
- **What `pawl` does well moves in.** Checks before the first paid turn,
  models pinned by the product, a record of every turn's usage, and a
  report across runs. `transcript` reads a coder's session as a digest
  (tool calls, failures, denials, files, tokens), so neither a person nor
  an agent reads raw session logs.
- Engine: a flow may park on a spent verification bound
  (`engine/FR-561`). The loop's gate kinds declare `expires?: false`, so a
  task waits on a person as long as it takes.

## Non-Goals

- A loop over the model API. The CLI keeps a product's hooks, which a
  product may rely on to keep an agent out of paths it must not read. An
  API tier is a later change with its own guard.
- Declaring that one task needs another. Tasks run in `tasks.md` order; a
  task that fails because an earlier one is parked parks too.
- A scope-creep oracle in the loop. New surface is graded by the gate the
  product names (`mix gatehouse.surface`, the contract grader's creep exit).
- Stacks other than a Mix project with `gatehouse` and OpenSpec.
- A hosted loop for other people's repositories, or its billing.
- A chat that runs tasks itself. The person's chat drives the loop's
  commands; scheduling, state, grading and bounds stay in the loop.
- Starting a loop when a change is approved, and planning a change in the
  loop: the draft `start-a-loop-when-a-change-is-approved`.
- A web page of runs. `status`, `log` and the MCP server cover it until a
  second product asks.
- Changing `pawl`. It keeps working for products that use it until they
  move; once one has moved, `pawl` is not run beside the loop for it.

## Capabilities

### New Capabilities

- `coding-loop`: `coding-loop/FR-001` to `coding-loop/FR-014`, and
  `coding-loop/FR-019` to `coding-loop/FR-024` (`FR-015` to `FR-018` are
  in `start-a-loop-when-a-change-is-approved`).

### Modified Capabilities

- `engine`: adds `engine/FR-561` (park on a spent verification bound).
- `model-access`: adds `model-access/FR-066` (the CLI tier reads a spent
  subscription as a refusal).

## Impact

- New `packages/lagrange_loop`: the flow, the coder role, the gate check,
  the worktree, the task picker, the mix tasks, the MCP server, a
  migration for its own database.
- `packages/lagrange_model_access`: `:delegated_cli` takes a
  `:setting_sources` option; its default stays `""`. `Cli.Events`
  classifies the harness's usage-limit result as refused for `:quota`.
- `packages/lagrange_engine`: `engine/FR-561`.
- `packages/gatehouse_openspec`: one public task parser in place of the
  three regexes in `status.ex`, `mutation_recorder.ex` and
  `pending_graders.ex`; the task picker reads it.
- `packages/gatehouse`: `mix gatehouse.run --json`; the moduledoc of
  `Gatehouse.Mutation` stops saying "never a gate", since a finish
  command may now be a mutation run.

## Consumers

- RESHER: replaces `scripts/pawl.sh` and `pawl.conf.sh` after its change
  151, and its `docs/agents/` loop instructions point at
  `mix lagrange.loop`; its ADR 0012 is superseded by a person. Cost: a local database for
  the loop. Escape hatch: keep running `pawl`.
- axonn: its build pipeline is not touched; it may reuse the engine
  requirements. Cost: none.
- Reelsberry. Cost: none until it adopts the package.
