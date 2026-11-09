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
verification bound is terminal (`declaration.ex:114`); the draft
`park-a-flow-on-a-spent-bound` changes that first.

RESHER's owner asked on 2026-11-04 that the loop be a Lagrange library for
products on the platform, not a tool for every stack, and that it run only
through the agent CLI. This change runs a change's tasks on a branch.
What a person needs around it comes after it, in drafts that act on its
runs: `drive-a-loop-from-a-chat-within-limits` (a server, a chat, holds
and the subscription), `review-and-land-a-finished-change` (the review,
the archive and the base) and `read-a-loops-sessions-and-report`.

## What Changes

- **A new package, `lagrange_loop`** (`only: [:dev, :test]`), with
  `mix lagrange.loop run CHANGE`, `setup`, `status`, `answer` and `log`.
  It starts the engine on the machine that holds the checkout, the
  developer's or a server, against one loop database per machine, with
  runs keyed by repository and change; it is never part of a product's
  release. Its settings are a `loop:` section of
  `.gatehouse.exs`, declared as a `Gatehouse.Config.Section` under
  `extensions:`; `only: [:dev, :test]` keeps the section loaded when CI
  runs the gates with `MIX_ENV=test`.
- **A run per task, a worktree per change.** The change gets a worktree and
  a branch `loop/<change>/<run>` from the product's configured base
  (`verification/FR-1003`: `base:`, then `main`), prepared as a session
  prepares its checkout (`testing/FR-1003`). Each open task of `tasks.md`
  that waits on no one is one engine run with one coder step.
- **The runner grades.** After the coder's turn the run's check runs
  `mix gatehouse.run precommit --base BASE --json` with
  `GATEHOUSE_ACTOR=agent` and the checks of `grade-what-an-agent-changed`,
  which also adds `--base` and `--json` (`verification/FR-1005`). The
  coder sees only the findings: file, line, message and the step's fix.
- **A session per batch, bounded.** The runner batches open tasks whose
  write sets overlap or whose apps match, in `tasks.md` order and across
  the changes of one line, up to `batch_tasks` (default 6), and one coder
  session runs the batch. Each task still gets its own check, commit,
  tick and validated JSON closing note. The session rotates at a task
  boundary when its peak context plus the next task's estimate passes
  `session_tokens` (default 220000), when the batch ends, a task parks,
  the restart ran or a task overflowed; a new session's first prompt is a
  handoff the loop builds from files and git, never a summary.
- **An overflow keeps its work.** At `soft_share` (default 0.8) of the
  budget the coder is told to stop at a stable point and write a partial
  note; at the budget the runner stops the session. The diff is kept
  under a ref of the run, a stable part is committed as a subtask, and
  the task ends `continue`, `split` or `rewrite`, each a run event with
  its reason.
- **A model per role and blast radius.** `loop: [models:]` may map
  `contained`, `coupled` and `critical` to different models for the
  coder, planner and reviewer, within the product's pins.
- **The coder runs the product's own skill.** Its first prompt invokes
  the skill the product's people use for the same step
  (`openspec-apply-change` with the change and the task number, by
  default), under the product's `CLAUDE.md`, hooks and settings. A
  product with no such skill gets the loop's built-in prompt.
- **A failed check goes back to the same coder, then to one restart.**
  The repair resumes the coder's session with the findings and the
  coder's own last answer, two rounds by default. Then the loop restarts
  the task once in a fresh session on the fallback model with a short
  failure summary. Past that the task parks with an ask to a person; the
  run is not failed.
- **A disputed contract parks a task, not the change.** The coder files a
  change request; the task waits with an ask, and the loop goes on with the
  next open task. A person answers with `mix lagrange.loop answer`,
  optionally after fixing the contract on the run's branch, and the same
  coder session resumes with the answer.
- **`status` says what a closed task and a session cost** in input,
  cache-creation, cache-read and output tokens, cost and wall time; per
  session the ramp-up before the first edit, the cache-read share and
  tokens per closed task; per model tier the cost, first-pass share,
  repairs and reviewer findings; overflows and their outcomes; and
  whether repairs, restarts and batching pay, with removal rules.
- **Every run ends with a named outcome**: converged, waiting on a person,
  stalled, refused for gaming, or harness fault. Each step and
  verdict is a run event; `log` prints them and the run feed shows them.
- **The coder runs through the agent CLI on the loop's machine** in the
  worktree, with the product's project settings loaded, so its agent
  settings and hooks apply there.
- **What `pawl` does well moves in.** Checks before the first paid turn,
  including a red base graded by the finish gate (`prepush` unless
  configured) in a scratch worktree, models pinned by the product, and a
  record of every turn's usage.
- A task parks through `engine/FR-561`. The loop's gate kinds declare
  `expires?: false`, so a task waits on a person as long as it takes.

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
- Running detached, the MCP server, `on_wait`, holds and the machine's
  limits: `drive-a-loop-from-a-chat-within-limits`.
- The reviewing agent, the archive and landing on the base:
  `review-and-land-a-finished-change`. Here a converged loop leaves its
  branch.
- Transcripts and the report: `read-a-loops-sessions-and-report`.
- Starting a loop when a change is approved, and planning a change in the
  loop: the draft `start-a-loop-when-a-change-is-approved`.
- Changing `pawl`. It keeps working for products that use it until they
  move; once one has moved, `pawl` is not run beside the loop for it.

## Capabilities

### New Capabilities

- `coding-loop`: `coding-loop/FR-001` to `coding-loop/FR-007`,
  `coding-loop/FR-021`, `coding-loop/FR-022`, `coding-loop/FR-033`,
  `coding-loop/FR-034` and `coding-loop/FR-051` to `coding-loop/FR-053`.
  Later drafts add the rest.

### Modified Capabilities

None.

## Impact

- New `packages/lagrange_loop`: the flow, the coder role, the gate check,
  the worktree, the task picker, the checks before the first turn, the
  mix tasks, a migration for its own database.
- `packages/lagrange_model_access`: `:delegated_cli` takes a
  `:setting_sources` option; its default stays `""`.
- `packages/gatehouse_openspec`: one public task parser in place of the
  three regexes in `status.ex`, `mutation_recorder.ex` and
  `pending_graders.ex`; the task picker reads it.
- `packages/gatehouse`: none; `mix gatehouse.run --json` comes from
  `grade-what-an-agent-changed`.

## Consumers

- RESHER: may run a change's tasks with it beside `pawl`; it replaces
  `pawl` with `review-and-land-a-finished-change`. Cost: a local
  database for the loop. Escape hatch: keep running `pawl`.
- axonn: its build pipeline is not touched; it may reuse the engine
  requirements. Cost: none.
- Reelsberry. Cost: none until it adopts the package.
