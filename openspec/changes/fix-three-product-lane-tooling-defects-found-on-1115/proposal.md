## Why

On 2026-11-15 three defects in Lagrange's lane and loop tooling stopped
product lanes in RESHER (design.md, Evidence):

- **A task commit in another language is refused.**
  `Gatehouse.OpenSpec.TaskCommit.message/3` takes the commit subject from
  the task text (`coding-loop/FR-237`). RESHER writes its `tasks.md` in
  Russian, and RESHER's commit-msg hook refuses a subject that is not
  English (`keep-repository-text-in-english`). `mix
  gatehouse.openspec.task_commit` takes no subject, so a lane cannot
  commit a task the documented way, and the loop's own task commits there
  are refused the same way.
- **The hand-back's trial merge lacks `node_modules`.** `mix
  gatehouse.handback` clones `deps` and `_build` into its throwaway
  worktree (`testing/FR-1034`) but not `assets/node_modules`, so the
  product's preflight there fails with "assets/node_modules is missing"
  on a lane that has it.
- **The agent CLI inherits the caller's config dir.** With no
  `accounts:` in the host profile the loop leaves the turn's environment
  alone, so a loop started from an orchestrator session runs every turn
  with that session's `CLAUDE_CONFIG_DIR`. When that dir is not signed in,
  the first turn fails and the run parks, and nothing says which dir was
  read.

## What Changes

- **A task commit takes an English subject (`coding-loop/FR-237`,
  MODIFIED).** The subject is, in order: `--subject TEXT` on `mix
  gatehouse.openspec.task_commit`, a `{subject: TEXT}` marker on the task,
  the `subject` field of the loop's closing note, or else the
  change's title and the task id, never the task text (SCR-002). A refusal by the commit-msg hook names `--subject` and
  `{subject:}`.
- **The trial merge has the lane's `node_modules` (`testing/FR-1295`).**
  `mix gatehouse.handback` clones each `node_modules` that sits beside a
  tracked `package.json` into the throwaway worktree, as it clones
  `deps`. A lane that lacks one is refused up front, naming the
  directory.
- **The loop names its config dir and checks the sign-in first
  (`coding-loop/FR-471`).** The default account runs with
  `CLAUDE_CONFIG_DIR` from `loop: [config_dir:]` (default `~/.claude` of
  the loop's user), never the caller's. Before the first coder turn of a
  change the loop runs `claude auth status --json` for each account, and
  refuses with a non-zero exit, naming each dir, its status and its
  sign-in command, when none is signed in.

## Non-Goals

- Lane setup's `node_modules` (`say-which-lane-setup-step-is-missing`).
  It installs them in a new lane; this change copies them into the
  hand-back's throwaway worktree.
- `mix lagrange.loop doctor` and the refusal of a change with tasks that
  need a signed-in CLI (`batch-the-tasks-that-need-a-signed-in-cli`,
  `coding-loop/FR-148`). Its `auth_status/1` agent callback is reused;
  whichever change lands first adds it.
- Accounts named in a host profile. They already set their own
  `CLAUDE_CONFIG_DIR`.
- Translating a product's `tasks.md`. A product keeps writing its tasks
  in its own language; only the commit subject must be English.

## Risks and decided questions

- A task with no given subject commits as the change's title and the
  task id, which says less than a written subject; the note's optional
  `subject` and the marker give a better one (design.md, D1, D2).
- One question stays open for the person: the default config dir
  (design.md, Open questions).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-237`; ADDED `coding-loop/FR-471`.
- `testing`: ADDED `testing/FR-1295` (in the `gates` spec, beside
  `testing/FR-1034`).

## Impact

- `packages/gatehouse_openspec`, the app `gatehouse_openspec`:
  `Gatehouse.OpenSpec.TaskCommit` (subject sources) and `mix
  gatehouse.openspec.task_commit` (`--subject`, the refusal text).
- `packages/gatehouse`, the app `gatehouse`: `Gatehouse.Handback`
  (`node_modules` in the trial worktree).
- `packages/lagrange_loop`, the app `lagrange_loop`:
  `Lagrange.Loop.Accounts` (the default account's env),
  `Lagrange.Loop.LimitHold` and `Lagrange.Loop.Skills` (the same dir),
  `Lagrange.Loop.Config` (`config_dir:`), `Lagrange.Loop.Preflight` (the
  sign-in check), `Lagrange.Loop.Agent` and `Lagrange.Loop.Agent.Cli`
  (`auth_status/1`), `Lagrange.Loop.Prompt` (the note's `subject`).
- The lane protocol's commit paragraph: `--subject`.
- No resource, attribute or migration.

## Metric

- RESHER lane task commits refused by the commit-msg hook for the
  subject's language: every one on 2026-11-15. Target 0.
- Hand-backs failing only on a missing `node_modules` in the trial
  worktree: every RESHER hand-back on 2026-11-15. Target 0.
- Runs parked because the agent CLI was not signed in, after a start
  that passed: target 0.
