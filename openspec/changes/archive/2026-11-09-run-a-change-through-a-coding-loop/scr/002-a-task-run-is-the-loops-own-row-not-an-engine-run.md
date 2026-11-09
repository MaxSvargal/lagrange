# SCR-002: a task's run is the loop's own row, not an engine run

Status: accepted

## Trigger

Signature: infeasible-as-written
Criterion: `coding-loop/FR-002`, `coding-loop/FR-007`
Iterations affected: 0 (raised while implementing task 1.1)
Cost to date on this criterion: $0.00

## Current text

> The loop SHALL take a change's tasks in `tasks.md` order and start one
> engine run for each task that is not ticked and waits on no one.

> The loop SHALL run the coder through the `:delegated_cli` tier on the
> machine the loop runs on, with the worktree as the working directory
> and the product's project settings loaded.

## Why the loop cannot satisfy it

An engine run needs the platform it belongs to. `Lagrange.Engine.Flow.Runner.start/3`
admits a run under a tenant's `scope:` for a project and a thread, and
the engine's own suite boots it through `LagrangeTestKit.start_platform/1`
with a product module, Oban and the migrations of eight trees (kernel,
billing, storage, model access, engine, observability and two of the
kernel's own). The loop runs inside a product's Mix project as a `:dev`
and `:test` dependency, where the product's own Lagrange platform is
configured on the product's repo; starting a second platform beside it
on the loop's database means two configurations of the same OTP apps in
one VM.

`:delegated_cli` (`Lagrange.ModelAccess.Cli.invoke/3`) derives the
working directory from a tenant's storage path and refuses a caller's
`:cd` (`cli.ex`, `refuse_supplied_cd/1`), so it cannot start the coder in
the product's worktree without a second launch path through the
platform's storage and credential layers.

## Fault layer

Spec

The requirement names the platform's runtime for a tool that runs on a
developer's checkout, where that runtime has no tenant, project or
storage to run in.

## Proposed replacement

> The loop SHALL take a change's tasks in `tasks.md` order and start one
> run of its own for each task that is not ticked and waits on no one: a
> row of the loop's database, keyed by repository root and change, whose
> state moves through `ash_state_machine` and whose events `log` prints.

> The loop SHALL run the coder through the agent CLI on the machine the
> loop runs on, launched by the loop with the worktree as the working
> directory, `--setting-sources project` and `--output-format
> stream-json`, and SHALL refuse to start when `loop: [tier:]` names any
> tier but `:delegated_cli`.

The semantics the engine would give (a check the runner judges, a
bounded repair resuming the coder's session, one restart, a park with
an ask that never expires, an answer that resumes the session) are the
loop's runner's, tested by the same scenarios. `:delegated_cli` still
takes the `:setting_sources` option of task 4.1, for a later move onto
the engine once it runs without a tenant.

## Behavior change?

**NO**

Every scenario of the change reads the same; only the store of a task's
run and the process that launches the CLI differ from the design.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the two sentences above)
- [x] design.md (One run per task; The agent CLI, on the loop's machine; The loop's state stays in Postgres)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests

## Alternatives considered

- Boot the platform inside the loop's VM on the loop's database.
  Rejected for this change: it doubles the product's platform
  configuration in one VM and needs a standalone tenant, project and
  thread per repository, which no draft specifies.
- Keep runs in files under the git directory. Rejected by the design:
  `status`, `log` and `answer` are separate processes acting on the same
  rows, and a file store needs a lock between them.

## Decision

By: orchestrator
Date: 2026-11-09
Rationale: Accepted as proposed under perm 1 of
~/.claude/standing-permissions.md: no behaviour change. The text
narrows to the code: `Lagrange.Loop.Store.TaskRun` holds a task's run
and `Lagrange.Loop.Agent.Cli` launches the CLI with
`--setting-sources project` and `--output-format stream-json`.
Applied to `specs/coding-loop/spec.md` (`coding-loop/FR-002` and
`coding-loop/FR-007`); no contract or task changes.
