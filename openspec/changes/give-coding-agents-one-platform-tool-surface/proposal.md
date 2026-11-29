## Why

The owner asked on 2026-11-29 (translated): "Agents may use some platform
tools; we must name them. There is no reason to duplicate every tool in
every workspace; why can't they run in one uniform way? What exactly do
agents need while they work, concretely?" And: "Research what the problems
are, how to cut tokens and speed up development. If agents call needless
tools or repeat them, optimize. Move work out of the agents onto the
platform."

MEASURED over the last 7 days of loop coder transcripts (295 sessions, 199
distinct tasks, RESHER and Lagrange; design.md, Evidence): 2.67M input
tokens per task, cache reads included. 31% of them carry reads made before
the first edit; 45% carry file reads and searches the coder ran through
Bash (`sed -n`, `cat`, `grep`) instead of the Read and Grep tools. The
product's skill body costs 10%, and 2.9% of all tokens are the same skill
loaded again by a later task of the batch. 52% of sessions make no edit:
59% of those never started (the CLI was not signed in or at its limit) and
41% of the rest wait on a task of the same change that is not built.

What the coder has today:

- Its tools are `Read,Edit,Write,Bash,Grep,Glob,Skill,TaskStop`
  (`packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex:33`), so every
  check, format, test and loop command runs through Bash in the slot.
- Its system prompt tells it to run `mix format` and
  `mix gatehouse.affected --since HEAD` itself
  (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:29`), and focused
  tests through `mix lagrange.focus`
  (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:44`).
- The turn-waits hook refuses an in-turn gate and waiting shells
  (`packages/lagrange_loop/priv/hooks/turn-waits.sh:1`,
  `packages/lagrange_loop/priv/hooks/turn-waits.rules:7`) and nothing
  else: loop tools, converges, ssh and `mix deps.get` run.
- A later task of a batch opens with the skill's invocation again
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1746`), while
  `coding-loop/FR-002` asks only for a prompt naming the change and task.

## What Changes

Built on this branch (each with its tests):

- **`coding-loop/FR-1941`: a read through Bash is capped.** The
  turn-waits hook hands every call it passes to `read-cap.sh`, which
  rewrites a command made only of reads (`cat`, `sed -n`, `head`, `tail`,
  `nl`, `awk`, `grep`, `rg`, `git grep`, `git show`, `ls`, `find`, `wc`)
  so that its output stops at 150 lines (60 for a search or listing),
  followed by one line naming the cut and how to read a range. Exit status
  is kept. Expected: 170k tokens per task.
- **`coding-loop/FR-1942`: the skill is invoked once per session.** A
  later task's prompt holds the fields without the invocation. Expected:
  up to 77k tokens per task.
- **`coding-loop/FR-1943`: platform-only commands are refused in a coder
  turn.** `mix lagrange.loop`, `mix host.converge` and `ansible-playbook`,
  `ssh`, `scp` and `rsync`, and `mix deps.get`, `deps.update` and
  `deps.unlock` are refused with one line naming what to do instead.
  Expected: 12k tokens per task and no slot-side converge or fetch.

Draft only, for a person to approve and the loop to build:

- **`coding-loop/FR-1944`: one named tool surface, the same in every
  workspace.** The platform installs one `lagrange` command on each loop
  host, never into a worktree: `lagrange task` (the task pack of
  `hand-each-coder-task-its-context-pack`), `lagrange check` (compile with
  warnings as errors, format check, affected tests and credo on the check
  host through the entry of `build-and-test-only-on-the-check-host`, only
  failures, capped), `lagrange format` (format on the check host, the
  patch back), `lagrange spec` (openspec check and id claims) and
  `lagrange search` (the code index of `let-agents-query-a-code-index`).
  Everything else is Read, Edit, Grep, Glob and `git -C` in the worktree.
  The coder's `Tools:` line and the turn-waits rules name the surface; Bash
  calls outside it and git are refused with the surface command that
  replaces them.
- **`coding-loop/FR-1945`: the platform formats and checks after the
  turn.** The runner runs `lagrange format` and `lagrange check` after
  each coder turn and sends back only the failures; the system prompt
  stops asking the coder to run them. Expected: 100k tokens per task.
- **`coding-loop/FR-1946`: a turn starts only when it can edit.** Before
  a coder turn the runner checks the CLI's sign-in and limit, that each
  `{after: X}` task is ticked with code on the branch, and that the slot is
  on the change's branch; a failed check waits without a turn. Expected:
  92k tokens per task and 152 empty sessions a week.
- **`coding-loop/FR-1947`: a slot coder loads only what it uses.** The
  coder's prompt drops `Follow lagrange-lane-protocol.` (the lane rules
  conflict with the runner committing), the skill listing holds only the
  role's skill, and the default coder skill becomes a short loop skill
  instead of the generic `openspec-apply-change`. Needs a person: it
  changes the default `coding-loop/FR-002` names. Expected: 190k tokens
  per task.

## Changes this completes or supersedes

- Completes `hand-each-coder-task-its-context-pack` (draft, branch
  `lane/lgtaskpack-1128`) and `let-agents-query-a-code-index` (draft,
  branch `lane/lgcodeindex-1128`): they become `lagrange task` and
  `lagrange search`.
- Builds on `build-and-test-only-on-the-check-host` (lane
  `lgnobuild130-1129`, running): `lagrange check` and `lagrange format`
  call its one entry and add no second route to the check host.
- Completes `run-a-coders-focused-tests-on-the-gate-host` and
  `bound-a-focused-run-and-send-it-without-a-build` (approved): the focused
  run is one verb of `lagrange check`.
- Completes `name-each-repositorys-mirror-once-and-end-empty-turns`
  (approved): `coding-loop/FR-782` ends an empty turn after 20 minutes;
  `coding-loop/FR-1946` keeps the measured causes from starting one.
- Completes `pack-the-operator-steps-into-tasks` (approved) for the
  agent's steps as that change does for the operator's.
- Feeds `route-turns-by-measured-results` and
  `keep-each-seat-full-of-coding-sessions` (approved): tokens per task and
  empty sessions are their inputs.
- Supersedes no approved requirement.

## Non-Goals

- The reviewer and the planner: 2 reviewer sessions and no planner session
  ran in the 7 days measured.
- Building the check-host entry, the task pack or the code index: their
  own changes do.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-1941`, `coding-loop/FR-1942`,
  `coding-loop/FR-1943`, `coding-loop/FR-1944`,
  `coding-loop/FR-1945`, `coding-loop/FR-1946`,
  `coding-loop/FR-1947`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/priv/hooks/read-cap.sh` (new),
  `packages/lagrange_loop/priv/hooks/turn-waits.sh`,
  `packages/lagrange_loop/priv/hooks/turn-waits.rules`,
  `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` (`Prompt.next/1`).

## Metric

- Input tokens per task over the 7 days after landing, by the scan of
  design.md, Evidence: 2.67M before; 2.41M expected after the three built
  items; about 1.8M after the whole change.
- Share of coder sessions with no edit: 52% before; under 20% after
  `coding-loop/FR-1946`.

Port: this change was written and implemented on the RESHER line of Lagrange (commits 376ddd5acd dce2050a6a, hotfix branch `hotfix/hf-approve-agenttools-1129`), which diverged from this main. Here it lands as its own change: cherry-pick those commits where they apply and resolve the rest against this main's code. Where a task names a gate on host 178, run the gates this repository's loop runs instead. Its requirements are renumbered FR-1941 to FR-1947 here: on that line FR-1933 to FR-1935 were also taken by `settle-mechanical-stops-before-an-ask`. Operator 2026-11-29 (translated): "Yes, apply the recommendations."
