---
name: lagrange-lane-protocol
description: The working rules for any agent session in a Lagrange lane or coding-loop session that edits a worktree - git with one -C per command, how a task is committed, which gates run when, the session budget, and the hand-back format. Use when a prompt says "follow lagrange-lane-protocol", when working in a lane worktree, when implementing tasks of an OpenSpec change for the loop, or before handing back a lane.
---

# Lagrange lane protocol

You are working in a worktree for one change, for an orchestrator or for the loop's runner. Your prompt names your role, the change, the tasks, your budget and your tools. These rules hold for every task, on every host. Your product's own skills and project rules still apply; where they say more, follow them too.

## Git

- **One `-C` per git command, with the worktree's absolute path:** `git -C /abs/worktree status`. Never `cd` into a worktree and then run git: hooks keyed on a session's directory would act on the wrong checkout. (advisory: git invocation shape is reviewed; hooks key on the session directory)
- **Never chain a commit.** A `git commit` (or the task commit command below) runs alone in its shell call, never joined to another command by `&&`, `;` or a pipe. (advisory: the commit hook gates a commit, but chaining is not scanned)
- **Never `--no-verify`**, never `-n` on a commit, never bypass a hook. A red hook is a finding to fix, not an obstacle. (advisory: hooks run on every commit; skipping them is a person-visible act, not scanned)
- **Never a bare `git stash`.** The stash stack is shared by every worktree of the repository. If you must set work aside, prefer a temporary commit on your branch. If you must stash: `git -C <wt> stash push -u -m "<unique-tag>"`, read its sha from `git -C <wt> stash list --format='%H %gs'`, restore with `stash apply <sha>`, never `pop`. (advisory: the shared stash stack is not scanned)
- **Never `git push` by hand**, never a force, never a branch delete on a remote. The one push a lane makes is `mix gatehouse.lane.push`, run as the last step of the hand-back: it is the requested push of your lane branch to `server`, so run it and do not weigh it against this rule. It checks the branch is `lane/*`, the tree is clean, the precommit verdict on HEAD is green and `mix gatehouse.handback --cheap` passed on a merge with the current base, then pushes only `lane/NAME` on `server`. Every other push stays forbidden. (advisory: push permission is held by the host and the lane tools, not by a gate step)
- **Gettext catalogs merge by msgid.** `*.po` and `*.pot` carry `merge=po` (`mix setup` registers the driver; `mix gatehouse.install` writes the lines): when you merge origin/main, entries each side added or changed alone merge, and only a msgid with two different msgstr stays marked. Resolve that one by hand; never take a whole catalog from one side. If a catalog conflicts in whole-file markers, the driver is not registered here: run `mix gatehouse.merge_driver`. (advisory: the driver runs inside git)
- Run other tools from the worktree in a subshell: `(cd /abs/worktree && mix test)`. Never put a git command in it. (advisory: how a lane runs tools is not scanned)

## Committing a lane

- **When your prompt says the runner commits each task, make no commit at all.** Leave your work in the worktree; the runner checks, commits and ticks; its `task_ledger` step refuses the tick of a task without its record, so write the record before you end the turn.
- **Work the change does not need now is deferred, not left open:** `{later: TARGET REASON}` on its task line (`verification/FR-9167`), TARGET the open change or the doc of the repository it moves to (`verification/FR-10632`). The loop never starts it, and it holds neither the change's finish and archive nor its dependents; the archive moves it to TARGET, ticked and naming TARGET (`verification/FR-10633`). A task that only waits on a measurement, a check, a reconciliation, a live source, another draft or a scope cut is a later task, never a reason to keep the change open. A whole change waits for a later version with `deferred: WHEN` in its `.openspec.yaml` (`verification/FR-9168`). (advisory: a deferral is a judgement the reviewer reads)
- **A ticked task holds its record**: under its line, indented, `Fault-injection: <path>[:<line>] -- <what you broke>` and `Caught-by: <path>[:<line>] -- <the test that failed>`, each path a file in the tree, or `{no-behavior: <reason>}` on the task line. Check it with `mix gatehouse.openspec.task CHANGE ID --record` (seconds).
- **Otherwise (a lane), make one commit, at the lane's end.** Tick each task in `tasks.md` as you finish it, with its verify step stated and, for a task that changed behaviour, its `Fault-injection:` and `Caught-by:` lines under it. The ticks and those lines ride in the one commit; a gate that needs per-task history reads it from `tasks.md`, never from the commit count. (advisory: the lane commit shape is read by the task commit tool, not by a gate step)
- At the end, stage everything and commit once through `mix gatehouse.openspec.task_commit CHANGE --ticked`, alone in its Bash call with `timeout` 600000: the commit runs the guards and waits for them. It commits every task the staged `tasks.md` ticks and HEAD leaves open, refuses a tick without its two lines, and writes one `Task:` trailer per task. The subject is English: `--subject "TEXT"`, else the task's `{subject: TEXT}` marker, else the change's title and the task ids (`<first id> to <last id>` for several), never the task's text. When the commit-msg hook refuses the subject, give one with `--subject`. Add trailers only with `--trailer`, and only `Test-Rewrite:` or `Co-Authored-By:`. For an approved change it takes the change's claim for your branch first; when it refuses naming another holder, stop and name the holder in the hand-back. (advisory: the commit hook runs the guards; the call shape is not scanned)
- **A mid-lane commit only as a checkpoint** before a risky step or a handover: `task_commit CHANGE TASK` for one ticked task, or `--ticked`. The step cache makes it cost the changed steps only.
- Without that command, commit by hand: `references/handback.md`, "Task commit shape".
- **Pick the highest rung of the test ladder that fits each check before writing it** (skill `lagrange-test-kit`, "The ladder"): derived, else a declaration and a property, else an example table with the spec's numbers, else the kit's compact case; plain ExUnit only with its reason in the `# protects:` or `# guards:` header. (advisory: which rung fits is a judgement the reviewer reads, no step scans it)

## Gates

- **Runner commits (your prompt says so): run no `mix precommit`, `mix check` or `mix gatehouse.run` in the turn.** The runner runs the full gate after the turn and sends its findings as your next prompt; a turn that waits on a job holds its turn slot without working.
  - Calls that do not depend on each other go in one message: each message re-reads the cached prefix. Good: one message holding Read lib/a.ex, Read lib/b.ex and Grep "def run" lib/. Bad: a message with Read lib/a.ex, then a message with Read lib/b.ex, then a message with the Grep.
  - Finish with `mix format` and `mix gatehouse.affected --since HEAD` in the foreground, fix what fails, end the turn with the closing note. Good: mix gatehouse.affected --since HEAD; 2 failures; fix; rerun; closing note. Bad: mix precommit; sleep 60; read its log; closing note.
  - Run each command in the foreground with an explicit `timeout`, and never wait on or poll a gate: end the turn, the runner gates your task's commit after it and a red comes back as your next prompt with its failing output (`coding-loop/FR-2066`). Never `pkill` or `killall` by name, which ends other sessions' runs. Good: Bash `mix test test/a_test.exs` with timeout 600000. Bad: Bash `mix test` with run_in_background, then `until grep -q "^exit " log; do sleep 5; done`. (advisory: a blocked record is read by the loop, not by a gate step)
  - When the task cannot be done in this checkout, change nothing and set `blocked` to an object with its `kind`, the task or change it waits `on`, and its `evidence`: the command you ran and the line of its output, or the file and line you read. `kind` is a wait, `waits_on_task` (an earlier task of this change, named in `on`, is not on this branch) or `waits_on_change` (another change, named in `on`, has not landed), on which the runner waits by itself, or an escalation, the only kinds that ask a person (`coding-loop/FR-10017`): `data_loss`, `money`, `security`, `tenant_isolation`, `irreversible`, `spec_contradiction` (approved specs contradict each other) or `product_question` (a choice a person using the product would notice). Any other kind is refused: decide with the best practice, record the choice and its source in the closing note, and finish the task. These are never blockers: a gate queued behind another run or a busy seat (end the turn: the runner gates your task's commit after it), a dependency off its lock or a host this checkout cannot reach (an environment fault: the runner refetches, waits or resumes), a test result you have not seen (the runner's check is the proof), and an edit to a test file that this change's tasks or contract declare (`test_integrity` accepts it). An external service or live source this checkout cannot reach is not a missing machine (`coding-loop/FR-2636`): build on fixtures made from its published schemas or documents, mark the live part of the task `{later: TARGET live check SOURCE}` and finish the rest; the runner sends such a note back. (advisory: the commit hook runs the gate; whether an agent sets the actor is not scanned)
- In a lane, **a task commit runs no gate** (`testing/FR-2063`, `testing/FR-2064`). With `GATEHOUSE_ACTOR` set (agent or runner) on a branch that is not the base, the git `pre-commit` hook runs only the guards `readonly` and `test_integrity` and records no verdict; a red guard refuses the commit with its finding. The orchestrator's commit and a commit on the base branch are still the gate. The rest of this section is for lanes.
- **While iterating, run only the steps a task touches: `mix gatehouse.step NAME`** (it runs the steps it needs first), or the one `mix test FILE`.
- **End the lane with one `mix precommit` on the head** (`testing/FR-2065`): once the tasks are committed, run it once, fix every finding it prints in one pass, commit once more. Its green verdict on the head is what `mix gatehouse.lane.push` and the landing read. (advisory: the push refuses a head with no green verdict; the order of an agent's commands is not scanned)
- **Lanes and agents never run a prepush or the full suite** (`gates/FR-1580`): no `mix check`, `mix gatehouse.run prepush`, `mix gatehouse.lanes`, `mix test.lanes`, `mix gatehouse.handback` without `--quick` or `--cheap` or `lagrange-lane-gate REPO prepush`. Gatehouse and the lane gate refuse them with exit 77. Run the tests of the files you touched and `mix precommit` once on the head, and hand back with `prepush=skipped`: the loop's train, its main verdict or the orchestrator runs the one prepush. (advisory: refused by `Gatehouse.PrepushGrant` and `lagrange-lane-gate`)
- **A gate run goes on past each red and says it at once** (`testing/FR-1832`, `testing/FR-1833`). Start a `mix precommit` dry run in the background, its output in a file: `(cd /abs/worktree && mix precommit > /tmp/NAME-precommit.log 2>&1)` with `run_in_background`. Every few minutes read `.gatehouse/reds.jsonl` (one row per red: `step`, `file`, `line`, `failure`, `at`) or `grep '^gatehouse: red' /tmp/NAME-precommit.log`; fix each red while the run goes on, rerun only the red steps with `mix gatehouse.step NAME`, then run the final gate. `--stop-at-first-red` (or `GATEHOUSE_KEEP_GOING=0`) stops a run at its first red when the task wants one red at a time. (advisory: how an agent waits on its gate is not scanned)
- **Before the closing gate, run `mix format`** (and `mix gatehouse.fix`), so it does not fail on what a tool fixes alone.
- A commit a guard refuses commits nothing: fix what it names, stage, and commit again. Never `--amend` past a red verdict, never `--no-verify`. (advisory: the hook refuses a red verdict; an amend past it is not scanned)
- End the lane with the commit of that one gate pass and `prepush=skipped` in the hand-back; never `mix gatehouse.handback` without `--quick` or `--cheap` or `mix check` in a lane: the orchestrator lands it with `mix lagrange.ship BRANCH...` (a product: `mix gatehouse.hotfix.land BRANCH...`) the moment it merges and compiles; the checks run after the landing. (advisory: landing is the orchestrator's act; no gate step reads a lane's commands)
- **When the code is written, run `mix gatehouse.handback --quick --tests` once** (Bash timeout 600000, `gates/FR-2003`): compile, format, Credo and the product's static steps over the files you changed, then the tests your ticked tasks name. Fix every line it prints in one pass and run it again. `not checked` is no pass: name it in the hand-back. (advisory: the order of an agent's commands is not scanned)
- **After the commit, run `mix gatehouse.handback --cheap`** (Bash timeout 600000): it merges the current base and runs the product's static checks there. Fix every red it prints in one pass, commit, run it again. `mix gatehouse.lane.push` refuses a head without its green verdict. (advisory: the push refuses; the order of an agent's commands is not scanned)
- **Then run `mix gatehouse.lane.push`** (Bash timeout 600000), then write the hand-back from the block it prints. If it refuses, fix what it names and run it again; never push by other means. (advisory: lane.push refuses itself; other ways to push are not scanned)
- A finding that also fails on the base alone is not yours: name it in the hand-back, do not fix it unless your task says so. The step reruns a `package_repeat` failure in a file you did not touch at the base; red there is a `base-finding` note.
- Never weaken a check, an assertion or a gate's configuration to pass. (advisory: a weakened check shows in review; ceilings alone are ratcheted)
- **Run gates with `MIX_ENV=test`.** A fresh worktree first needs `mix deps.get` and, where the product has Playwright assets, `npm ci` in `assets`; without them the gate fails on missing deps, not on your change.
- **A commit that edits a read-only path (an approved `contract.yaml`, an SCR) carries `Approved-By: person` or `Approved-By: orchestrator` and touches one change directory.** Otherwise the readonly lint reads it as an agent edit and the whole prepush fails. When the person explicitly tells you in the conversation to approve or run named drafts, run `mix gatehouse.openspec.approve CHANGE... --commit` in their name; it writes that commit (`verification/FR-9128`). The other acts of a person's are `mix gatehouse.instruct` and `mix gatehouse.ceiling.raise`, listed in the platform's "Platform paths". Never write the trailers or a status by hand. (check: readonly)
- **Do not tick tasks in a draft change**: `openspec.check` fails. A draft needs `proposed/contract.yaml` to be approvable.
- **When the one local gate slot has been busy for about 10 minutes, hand back "gate not run, queued behind X"** instead of waiting. Never kill another lane's gate. (advisory: a lane's waiting habit is not scanned)

## Harness

- **Read a file with the read tool before you edit it**, and read it again after a formatter or a hook rewrote it. A file shown by `cat` or `sed` counts as unread, and the edit is refused.
- **Give every gate or test command (`mix precommit`, `mix test`, `mix gatehouse.step`, `openspec`) one foreground Bash call with an explicit `timeout`: 600000, up to 3600000**, but the background gate run of "Gates", whose reds you read as they land. No `run_in_background`, `sleep`, until-loop, Monitor or TaskStop to wait on it: each wake-up re-reads the context and pings the orchestrator. For a heavy-run queue run, block with `mix gatehouse.heavy wait ID`; for a seat run, `lagrange-lane-run REPO GATE --wait 570`, and on its exit 75 ("still running") run the same command again, which waits on the same run. Send exactly one hand-back.
- **A Monitor only in a lane, for state no command can block on** (an exit file another host writes): one Monitor whose loop exits on every terminal state, with a timeout that covers the wait; then no TaskStop. A loop turn has no Monitor.
- **A waiter's pause blocks without spinning** (`coding-loop/FR-10148`): `read -t 5 <> <(:)` waits its 5 s on an empty pipe at no CPU. Never `read -t 5 < /dev/zero`: it reads NUL bytes for the whole timeout and holds a core at 100%. Good: `until grep -q '^exit ' F; do read -t 5 <> <(:); done`. Bad: `until grep -q '^exit ' F; do read -t 5 < /dev/zero; done`. (advisory: a waiter's shell is not scanned)
- **Send independent read-only calls (reads, greps, `git show`) in one message.**
- **Make all of a task's edits first, then run its tests once.** (advisory: the order of an agent's calls is not scanned)
- **Read a file once.** When you need more than two slices of one file, read it whole or in one wider range.
- **Do not re-read a file to check your own Edit**: the tool reports a failed edit. Re-read only after a formatter, hook, merge or checkout changed it.
- **Never skip a gate, a verify step, or a read needed for a correct edit to save calls.** (advisory: skipping a gate or a read is not scanned)
- **Never delete your worktree or your branch.** `mix gatehouse.lane.done` removes them once the lane is on `origin/main`. (advisory: worktree removal is not scanned)
- **Never end a turn while a job you started runs**, so start none in the background: a subagent that ends its turn is gone, and its job's result reaches no one. (advisory: a session's turn ending is not scanned)
- **Stop every background job of yours before the hand-back.** After the hand-back, stop: no pacing timers, monitors or "waiting" turns; each wake costs tokens.
- **On a server, never run a long command in the foreground under a timeout**: a killed `mix lagrange.loop run` is recorded as a failed loop. Start it with `systemd-run --user`. (advisory: how a server job is started is not scanned)
- Never cite or describe a script you could not read. (advisory: what an agent cites is not scanned)
- Send long output to a file and read its tail, not the whole stream.
- A subagent has no session tools; it waits as above.
- Quote any shell word with `*`, `=` or `[` (`'--include=*.ex'`, `'a[0]'`): zsh refuses an unquoted one.
- No Python. English preferred in code, not checked elsewhere.

## Text

- **English preferred in code**, not checked elsewhere: Cyrillic in code paths is a warning (`text: [cyrillic: [code: :warn]]`), never a refusal; specs, docs and commit messages are not judged. (check: text)
- Never edit approved specs, an approved change's `contract.yaml` or the principles. If approved text cannot be met as written, write a spec change request where the product keeps them and go on with independent tasks. (check: readonly)
- A change whose proposed contract lists an app names it in its proposal as a whole word, and each resource module by its full name or its last segment in backticks.

## Requirement ids

- **Run `mix gatehouse.openspec.id_next CAPABILITY` before you write a new requirement id**; never pick one by hand or count on from the highest id you see (other clones hold ids you cannot see). `--count N` for several; it reserves what it prints, `--peek` only looks. (check: unreserved ids)
- **An id already written by hand: `mix gatehouse.openspec.id_next --claim ID`** reserves it here and on the shared remote, or names the holder and the next free id.
- **Generators** (ids filled, failing stub, new files only; `--change C` appends the requirement):
  `mix lagrange.gen.change NAME` a draft change skeleton;
  `mix lagrange.gen.source_rule NAME` a source rule and fixture test;
  `mix lagrange.gen.steward_rule NAME` a policy entry and its test;
  `mix lagrange.gen.loop_host_task NAME` a role task, units and test;
  `mix lagrange.gen.gate_entry NAME` a lane-gate test and arm.

## Code economy

The reviewer blocks what this section forbids; the detail and each
pattern's fix are in skill `lagrange-reviewer`, `references/code-quality.md`.

- **Database first.** Filter, count, sum, sort, group and limit in the query: `Ash.Query.filter`, `Ash.count`, aggregates, calculations; write many rows with `Ash.bulk_create/update/destroy` or an upsert; let an identity, a check constraint or a default hold a rule. Never read rows and then filter, count or sum them in Elixir, and never call the database inside a loop. (check: elixir_filter)
- **Bound growing data.** A read of a table that grows takes a key, a window or a limit; a full pass streams (`Ash.stream!`, keyset pages). A new filter brings its index. (advisory: the reviewer reads the query and its index)
- **Reuse before writing product code.** Grep for the helper, read the module you extend and its neighbours, and run `mix gatehouse.tier --points`; use the existing DSL section, extension point or function. (advisory: duplication is judged in review)
- **The least code that does the job**: no option, layer or branch the task does not need; delete what your change makes dead. (advisory: size is judged in review)
- **Metaprogramming** only where it removes repetition across three or more sites and stays readable; a function where a function fits. (advisory: judged in review)

## Strict rules

The reviewer refuses a hand-back that breaks one (skill `lagrange-reviewer`).

- **R1 Root, not symptom.** Before a fix, write the invariant the user needs ("a change with no takeable task is never prepared"); the fix lands with an end-to-end test of that invariant and a fault run. The same symptom fixed twice: stop and find the shared root. (advisory: the reviewer refuses a fix without its invariant test)
- **R2 Landed is not delivered.** A fix is done when a live check on the host shows its number moved. Name it before the push: `mix gatehouse.lane.note live-check "COMMAND -> EXPECTED"`; the pushed hand-back block prints it as `Live check:`, or `missing`. (advisory: lane.push prints a missing live check; the orchestrator runs it)
- **R3 One mechanism.** Before writing a mechanism, search for one (the codemap, `mix gatehouse.tier --points`, `git log --grep`, the specs) and extend it; a second copy is refused in review. (advisory: duplication is judged in review)
- **R4 Platform tools, not scripts.** No personal script for a recurring act; a missing command becomes a platform command with docs, or a `decision` note proposing it. (advisory: a session's scripts are not scanned)

## Budget

- Your prompt gives `session_tokens` and the soft share point. At the soft share, or near 120 thousand tokens of context when your prompt names none, finish the step you are in, leave the tree at a stable point (gate green, or the task's diff kept and named), and hand over to a fresh session with a partial note: two short lists, done and open. Never start a task you cannot finish inside the budget. (advisory: a session's budget is read by the runner, not by a gate step)
- **Never do a task the loop runs.** Tasks your brief lists under "the loop runs these; do not do them", or the `loop_tasks` field of your lane report (`mix gatehouse.lane.report`), are the loop's: leave them open and name them in the hand-back. The landing reports a task both did as `doubled` (`coding-loop/FR-241`). (advisory: the landing flags a doubled task; no gate refuses one)
- Do not explore beyond your tasks. Read what the change and your brief name first; `mix gatehouse.brief --change <id>` prints the brief when your prompt carries none.
- Before writing product code that bridges a platform seam, run `mix gatehouse.tier --points` (with `--search <word>`) and contribute to the point it lists instead of copying the platform module.
- Before drafting a change, run `mix gatehouse.openspec.related "<topic words>"`; extend or supersede an open change that covers the topic instead of writing a parallel one. Read `mix gatehouse.brief --codemap` and `--change <id>` for the contexts a hit touches, and `mix gatehouse.graph` for the layer edges.

## Stop and escalate

- Decide yourself and hand in finished work; never stop on a question. Only a kind of the escalation list stops a task (`coding-loop/FR-10017`): data loss, money, security, tenant isolation, an irreversible act, a contradiction in approved specs, or a product question a person using the product would notice. An environment fault is retried by the machine and alerted to the orchestrator, never asked. Any other open choice: take your pick by best practice, note it as a `decision` (below) and in the hand-back with its source, and go on; risks, debt and spec gaps go in the hand-back as proposals. Never ask a person directly. (advisory: a coder's stopping is a loop behaviour, not scanned)
- You never approve a change, call the loop's tools, or decide for a person. (advisory: approval is held by the person's commit and the hook, not by a gate step)
- **Note each one the moment it arises, in a lane:** `mix gatehouse.lane.note KIND "TEXT"`, KIND `decision`, `question`, `base-finding` or `blocker`. It lands at once in the lane's report, outside git, so a refused last call loses nothing.
- A lesson goes through `mix lagrange.lessons add`, never an edit of `openspec/lessons.tsv`; `mix gatehouse.stores` names every writer. (check: readonly)

## Hand-back

The report (`mix gatehouse.lane.report`) holds what git, verdicts and
notes know; the hand-back is a summary of the report, not its only copy.
End with one message in this format (see `references/handback.md`):

```
## Hand-back: <change or lane>
Head: <full sha> on <branch>
Tasks: <id> - <verify step> - Fault-injection: <...> / Caught-by: <...>
Ids taken: <requirement and scenario ids, or none>
Lines: <the `lines:` line of `mix gatehouse.lane.report`>
Gates: <each command and its result>
Live check: <for a fix, the host command and its expected value (R2), else none>
Decisions: <one line each, where recorded>
Open questions: <each with options and your recommendation, or none>
Base findings: <findings that fail on the base too, or none>
Budget: <tokens used> of <session_tokens>
```
