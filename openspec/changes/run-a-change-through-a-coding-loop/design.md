## Context

`pawl` grades in bash: it picks a task, runs a fresh agent in a worktree,
runs the gate table after the agent exits and maps the result to an exit
code. The engine grades the same way in Elixir for axonn's build pipeline:
a writer step, a check the runner judges, a bound on repairs, escalation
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
- **The writer's session is resumed inside a task, fresh across tasks.**
  Inside a task the repair resumes the session (`resumes_role_session` on,
  by default for the loop's writer), with the findings carried. A new task
  starts a fresh session, as `pawl` does for every iteration, so one task's
  wrong turn does not leak into the next.
- **The gate is a command, the check is one module.** The loop's check runs
  `mix gatehouse.run GATE --base BASE` in the worktree (`--base` comes
  from `verification/FR-1005`), reads each failed step's findings with
  `mix gatehouse.step NAME --format json` and answers the verdict. A
  product names the gate in config; it writes no check module.
- **A change request is an OpenSpec file, the ask points at it.** The writer
  writes it where the product's dialect keeps them (`scr/` in the change, or
  a question under `openspec/questions/`). The ask carries its path; the
  answer resumes the writer with the person's words and the file.
- **Local CLI only.** The writer runs through `lagrange_model_access`'s
  `:delegated_cli` with the worktree as its working directory, so the
  product's `.claude/settings.json` and hooks apply.

## Reuse record

- `Lagrange.Engine.Flow`, `Lagrange.Engine.Check`, `resumes_role_session`,
  `Lagrange.Engine.Escalation`, gates and asks, the run feed.
- Gate kinds with `expires?: false` (`pipeline/dsl/extension.ex:324`) for
  the loop's asks, instead of a new expiry option.
- `Flow.status/2` and `Flow.runs_for/2` from
  `split-the-flow-runtime-from-agent-words` for `status` and `log`; this is
  why the change depends on it.
- `lagrange_model_access` `:delegated_cli` and its confinement.
- `gatehouse` runs and JSON findings; `gatehouse_openspec`'s tree and task
  parser; `testing/FR-1003` for preparing the worktree.
- From `pawl`: the outcome names behind exits 0, 10, 12, 13, 14, 16 and 20+,
  and the stall rules (no line moved; the same criterion failing three
  times).

## Risks / Trade-offs

- **A database on the developer's machine.** The engine stores runs in
  Postgres; the loop needs one, apart from the product's.
- **Resuming a session carries a wrong turn forward** inside a task. The
  bound limits it, and parking hands it to a person.
- **Moving on past a parked task** may waste a run on a task that needed
  it. The cost is one failed check per dependent task.

## Open Questions

- Does scope creep (exit 13 in `pawl`) need a product oracle, or is a
  check on new public surface (`mix gatehouse.surface`) enough?
- Should a task be able to declare the task it needs, so the loop skips it
  while that one waits?
- Is the loop's database one per machine, or one per product?
