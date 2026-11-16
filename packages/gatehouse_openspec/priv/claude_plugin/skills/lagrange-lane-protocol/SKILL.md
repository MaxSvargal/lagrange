---
name: lagrange-lane-protocol
description: The working rules for any agent session in a Lagrange lane or coding-loop session that edits a worktree - git with one -C per command, how a task is committed, which gates run when, the session budget, and the hand-back format. Use when a prompt says "follow lagrange-lane-protocol", when working in a lane worktree, when implementing tasks of an OpenSpec change for the loop, or before handing back a lane.
---

# Lagrange lane protocol

You are working in a worktree for one change, for an orchestrator or
for the loop's runner. Your prompt names your role, the change, the
tasks, your budget and your tools. These rules hold for every task, on
every host. Your product's own skills and project rules still apply;
where they say more, follow them too.

## Git

- **One `-C` per git command, with the worktree's absolute path:**
  `git -C /abs/worktree status`. Never `cd` into a worktree and then
  run git: hooks keyed on a session's directory would act on the wrong
  checkout.
- **Never chain a commit.** A `git commit` (or the task commit command
  below) runs alone in its shell call, never joined to another command
  by `&&`, `;` or a pipe.
- **Never `--no-verify`**, never `-n` on a commit, never bypass a hook.
  A red hook is a finding to fix, not an obstacle.
- **Never a bare `git stash`.** The stash stack is shared by every
  worktree of the repository. If you must set work aside, prefer a
  temporary commit on your branch. If you must stash: `git -C <wt> stash
  push -u -m "<unique-tag>"`, read its sha from `git -C <wt> stash list
  --format='%H %gs'`, restore with `stash apply <sha>`, never `pop`.
- **Never `git push` by hand**, never a force, never a branch delete on a
  remote. The one push a lane makes is `mix gatehouse.lane.push`, run as
  the last step of the hand-back: it is the requested push of your lane
  branch to `server`, so run it and do not weigh it against this rule. It
  checks the branch is `lane/*`, the tree is clean and `mix precommit` is
  green for HEAD, then pushes only `lane/NAME` on `server`. Every other
  push stays forbidden.
- Run other tools from the worktree in a subshell:
  `(cd /abs/worktree && mix test)`. Never put a git command in it.

## Committing a task

- **When your prompt says the runner commits each task, make no commit
  at all.** Leave your work in the worktree; the runner checks,
  commits and ticks.
- Otherwise (a lane), commit each task once, after its gate is green,
  through `mix gatehouse.openspec.task_commit CHANGE TASK`. It writes
  the one commit shape the runner writes (subject, `Change:` and
  `Task:` trailers). Stage your files and the tick in `tasks.md` first.
  Add trailers only with `--trailer`, and only `Test-Rewrite:`
  or `Co-Authored-By:`.
- Until that command exists in the product, commit with
  `git -C <wt> commit` and the same shape by hand:
  `references/handback.md`, "Task commit shape".
- Tick a task only with its verify step stated, and, for a task that
  changed behaviour, its `Fault-injection:` and `Caught-by:` lines
  under it.

## Gates

- After each task: the product's commit gate (`mix precommit` where the
  product defines it). Fix everything it reports before the next task.
- **Before the first gate of a task, run `mix format`** (and `mix
  gatehouse.fix` where it has fixes), so the gate does not fail on what
  a tool fixes alone.
- **After a red `mix precommit`, fix, then rerun only the failed steps:
  `mix gatehouse.step NAME`** (it runs the steps it needs first). For a
  product whose precommit is one alias step, rerun only the failing
  command (a `mix test FILE`, or its lint on that file). Then run one full
  `mix precommit` before the task commit. Never rerun the whole gate
  after each fix: it takes 10-40 minutes under load.
- Run a gate as one command with an explicit Bash `timeout` and wait for
  it (see Harness). Prefer `mix gatehouse.step NAME` reruns: they are short.
- Under the plugin's hooks a commit runs only the guards in front; the
  rest of the gate runs after it and records a verdict. A commit on top
  of a red verdict is refused with its findings: fix them and
  `git commit --amend`.
- End the lane with one `mix precommit`; never `mix gatehouse.handback` or `mix prepush` in a lane: the orchestrator lands it with `mix lagrange.land BRANCH... --batch NAME --push`.
- **After the last commit and that `mix precommit`, run `mix gatehouse.lane.push`** (Bash timeout 600000), then write the hand-back from the block it prints. If it refuses, fix what it names and run it again; never push by other means.
- Before handing back a change that edits specs:
  `openspec validate <change> --strict`, `mix gatehouse.openspec.ids`
  (no collision) and `mix gatehouse.openspec.check`.
- A finding that also fails on the base alone is not yours: name it in
  the hand-back, do not fix it unless your task says so.
- Never weaken a check, an assertion or a gate's configuration to pass.
- **Run gates with `MIX_ENV=test`.** A fresh worktree first needs `mix deps.get`
  and, where the product has Playwright assets, `npm ci` in `assets`; without
  them the gate fails on missing deps, not on your change.
- **A commit that edits a read-only path (an approved `contract.yaml`, an
  SCR) carries `Approved-By: person` or `Approved-By: orchestrator` and
  touches one change directory.** Otherwise the readonly lint reads it as an
  agent edit and the whole prepush fails.
- **Do not tick tasks in a draft change**: `openspec.check` fails. A draft
  needs `proposed/contract.yaml` to be approvable.
- **When the one local gate slot has been busy for about 10 minutes, hand
  back "gate not run, queued behind X"** instead of waiting. Never kill
  another lane's gate.
- A reworded commit with the same tree still needs a new gate run, because
  the pass is keyed by commit; this holds until the tree-keyed pass lands.

## Harness

- **Read a file with the read tool before you edit it**, and read it
  again after a formatter or a hook rewrote it. A file shown by `cat`
  or `sed` counts as unread, and the edit is refused.
- **Give every gate or test command (`mix precommit`, `mix test`, `mix gatehouse.step`, `openspec`) one Bash call with an explicit `timeout`: 600000, up to 3600000.** If the harness backgrounds it, end the step and wait for its completion notice. Add no `sleep`, until-loop, Monitor or TaskStop for a job the harness tracks: each wake-up pings the orchestrator. Send exactly one hand-back.
- **A Monitor until-loop only for state the harness cannot track** (an exit file another process or host writes): one Monitor whose loop exits on every terminal state, with a timeout that covers the wait; then no TaskStop. Never `sleep`.
- **Send independent read-only calls (reads, greps, `git show`) in one message.**
- **Read a file once.** When you need more than two slices of one file, read it whole or in one wider range.
- **Do not re-read a file to check your own Edit**: the tool reports a failed edit. Re-read only after a formatter, hook, merge or checkout changed it.
- **Never skip a gate, a verify step, or a read needed for a correct edit to save calls.**
- **Never delete your worktree or your branch.** `mix gatehouse.lane.done`
  removes them once the lane is on `origin/main`.
- **Never end a turn while a job you started runs.** Waiting for its completion notice is the way to wait; a Monitor you started ends on its own. A subagent that ends its turn is gone; its job's result reaches no one.
- **Stop every background job of yours before the hand-back.** After the
  hand-back, stop: no pacing timers, monitors or "waiting" turns; each wake
  costs tokens.
- **On a server, never run a long command in the foreground under a
  timeout**: a killed `mix lagrange.loop run` is recorded as a failed loop.
  Start it with `systemd-run --user`.
- Never cite or describe a script you could not read.
- Send long output to a file and read its tail, not the whole stream.
- A subagent has no session tools; it waits as above.
- Quote any shell word with `*`, `=` or `[` (`'--include=*.ex'`, `'a[0]'`): zsh refuses an unquoted one.
- No Python. English only in the repository.

## Text

- **English only** in every repository text: code, comments, specs,
  commit messages, file names. Speak to a person in their language
  only in chat.
- Never edit approved specs, any `contract.yaml` or the principles. If
  approved text cannot be met as written, write a spec change request
  where the product keeps them and go on with independent tasks.
- A change whose proposed contract lists an app names it in its
  proposal as a whole word, and each resource module by its full name
  or its last segment in backticks.

## Requirement ids

- **Run `mix gatehouse.openspec.id_next CAPABILITY` before you write a
  new requirement id**, and use the ids it prints. Never pick one by
  hand, never count on from the highest id you can see: other lanes
  and clones hold ids you cannot see (FR-310 was taken twice that way). Add `--count N` for several.
- It reserves what it prints, so do not run it twice for one id.
  `--peek` only looks and reserves nothing.
- **An id you already wrote by hand: `mix gatehouse.openspec.id_next
  --claim ID`** reserves it for your branch, here and on the shared
  remote, or names the branch that holds it and the next free id.

## Budget

- Your prompt gives `session_tokens` and the soft share point. At the
  soft share, finish the step you are in, leave the tree at a stable
  point (gate green, or the task's diff kept and named), and hand back
  with a partial note. Never start a task you cannot finish inside the
  budget.
- Do not explore beyond your tasks. Read what the change and your
  brief name first; `mix gatehouse.brief --change <id>` prints the
  brief when your prompt carries none.

## Stop and escalate

- A question the files cannot answer, a contradiction between specs, or
  a choice a person would notice: do not guess and do not ask a person
  directly. Write it in your hand-back (or the closing note's ask, in
  the loop) with the options you see, then go on with independent
  tasks.
- You never approve a change, call the loop's tools, or decide for a
  person.
- **Note each one the moment it arises, in a lane:**
  `mix gatehouse.lane.note KIND "TEXT"`, KIND `decision`, `question`,
  `base-finding` or `blocker`. It lands at once in the lane's report,
  outside git, so a refused last call loses nothing.

## Hand-back

The lane's report (`mix gatehouse.lane.report`) holds what git, the
verdicts and your notes know; your final message's hand-back is a
summary of the report, not its only copy. End your session with one
message in this format (details and an example: `references/handback.md`):

```
## Hand-back: <change or lane>
Head: <full sha> on <branch>
Tasks: <id> - <verify step> - Fault-injection: <...> / Caught-by: <...>
Ids taken: <requirement and scenario ids, or none>
Gates: <each command and its result>
Decisions: <one line each, where recorded>
Open questions: <each with options and your recommendation, or none>
Base findings: <findings that fail on the base too, or none>
Budget: <tokens used> of <session_tokens>
```
