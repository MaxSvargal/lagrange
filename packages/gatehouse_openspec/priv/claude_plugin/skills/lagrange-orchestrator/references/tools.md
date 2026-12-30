# Tools and commands

The loop's MCP server is `mix lagrange.loop mcp`, registered in the chat's
MCP settings under the name `lagrange-loop`, usually over SSH to the
loop's machine:

```
claude mcp add lagrange-loop -- ssh HOST 'cd /srv/PRODUCT && mix lagrange.loop mcp'
```

In a product's checkout, `mix gatehouse.openspec.skills --role operator
--agents claude,codex` installs this skill and the `lagrange-loop` MCP
entry, git-ignored, in this checkout only. For Claude Code it also enables
the gatehouse-openspec plugin at local scope (`.claude/settings.local.json`),
so its hooks run in the product's sessions. When the estate names a loop
host for the product, the entry is `ssh LOOP_OWNER@ADDRESS 'cd
~/loops/PRODUCT && mix lagrange.loop mcp'`, never the local store; on the
loop host itself it stays `mix lagrange.loop mcp`.

Start a session as the orchestrator: in Claude Code, `claude --agent
gatehouse-openspec:lagrange-orchestrator`, the plugin's agent, which only
loads this skill; in Codex or Cursor, which run no plugin agent, set
`LAGRANGE_ROLE=orchestrator` and ask for this skill by name in the first
message. Where the plugin's SessionStart hook runs, it then prepares the
opening block.

Loading this skill or starting as the plugin's agent marks the session an
orchestrator on the machine where the chat runs, wherever `brief` runs.
After each compaction the plugin then tells the session to load this skill
again, run `brief --orchestrator` through the host's MCP server or ssh
before any other loop call, start the inbox wait, and read the memory
index's hard rules. Do that first.

Each tool is one `mix lagrange.loop` command, named `mcp__lagrange-loop__<command>`,
taking the command line's arguments. Below, calls are written in command
line form. While a chat is connected the loop counts an orchestrator as
present; agents the loop runs never get these tools.

With no server connected but the loop installed in the product
(`Mix.Tasks.Lagrange.Loop` loads), run the same commands locally on the
command line, `mix lagrange.loop` followed by the command and its
arguments. The loop then runs the same way it does on its machine.

`--by orchestrator` goes on every deciding command you call on your own:
`answer`, `approve`, `priority`, `pause`, `resume`, `stop`, `deploy`,
`escalate`, `accept`, `reject`. Drop it only when you relay the operator's own words
or the operator named the act. `accept` and `reject` are the person's
even then: relay them only with the operator's explicit words.

## Read

| Command | Use it for |
|---|---|
| `brief --orchestrator` (`--opening`, `--json`, `--read-only`) | the first loop call of a session and its only state read: loops, lanes, merge queue, waiting items, holds, plan, decisions, settings, `rev:`, `state-hash:`, presence; `--opening` adds hosts, metrics, observations, proposals, questions and unfinished work, a failed section saying unavailable |
| `hosts` / `hosts check [NAME] --json` | the person's loop hosts of this product, and what each can do: ready, no_loop, unreachable or denied |
| `ledger list` | the open lane, merge and plan entries and the decisions |
| `ledger repeats [--days N] [--json]` | your decision shapes of the last 14 days with count and keys, marked delegate from `delegate_after:` (default 3) on, read in the proactive pass |
| `view decisions`, `view queue`, `view --check` | the decision log and the merge queue rendered for a person, and the check that reports a hand edit; never read back |
| `handoff --check [--compacted] [--context-tokens N] [--since TIME]` | whether a hand-off is due: `due: compaction`, `due: context`, `due: landings` or `due: none` |
| `status` | loops, runs, holds, inbox, budget and pace, knobs, live sessions' peak context and budget left, orchestrator presence |
| `inbox --for orchestrator` / `inbox --for person` / `inbox --wait SECONDS` | items waiting on a decision, with reason and evidence path; `--wait` returns when one opens or at the timeout; run it in the background as the last act of a loop-mode turn |
| `window open` / `window close --note TEXT` / `window --check [--compacted] [--context-tokens N]` | the orchestrator's window: open one and its plan, review it and open the next, or whether one is due: `due: window` or `due: none` (`references/handoff.md`, "Windows") |
| `log` | run events, each with its actor |
| `results` | landed changes and their review state |
| `roadmap` | waves and order, from `mix gatehouse.openspec.roadmap --json` |
| `metrics --weeks N --json` | weekly and per-tier figures the controller reads |
| `report --since 7d` | whether the loop pays: converged and parked tasks, repairs, cost per converged task |
| `transcript RUN` (`--task`, `--full`, `--search TEXT`) | a session's digest: tool calls, failures, denials, files, verdict, tokens |
| `limits` | the machine's concurrent turn limit (set it only when the operator asks) |
| `rules` | standing approval rules, their mode, pause and signal |
| `scr list` | change requests with state, verdict, evidence |
| `tune` / `tune --dry-run` | knobs, bounds, windows; the controller's next step |

### Decisions the loop made without an ask

The host's verdict stream holds an audit row for each ask the loop
decided itself; read them in your review beside the open asks. A rule
answer row names the rule that merged a base conflict a tool resolves (a
lock file or a merge driver). A standing decision row names the setting
of the product's standing loop settings that decided the ask: for an
overflow, the subtasks it split the task into and their summed estimate;
for a moved base, the paths an agent resolved and the merge commit.

## Decide (yours, with `--by orchestrator`)

| Command | When |
|---|---|
| `answer RUN TEXT` | an orchestrator item you can answer from the evidence (a park, a twice-rejected request, a plan finding, an overflow left open) |
| `approve CHANGE...` | a person's draft that validates and needs no person; it runs `mix gatehouse.openspec.approve --commit` |
| `priority CHANGE N` or `priority A=N B=M ...` (N as none clears it) | order of startable changes; several in one commit |
| `pause LOOP` / `pause --all` / `pause --staging` | stop starts on a loop, the machine, or staging deploys; your pause of a loop, a change or the unprioritized starts names its lift (`--lift TEXT`, `--lifts COND` or `--until-event EVENT`) or is refused (`coding-loop/FR-1896`) |
| `resume LOOP` / `resume --all` / `resume --staging` | lift a hold you set, or the staging hold once its cause is fixed |
| `pause --change CHANGE --lift TEXT [--reason TEXT]` | hold one change and stop the loops that run it, their work kept and claims released; every other change keeps running. For a change a lane runs, take `claim --branch lane/X CHANGE`, not a free-text hold |
| `pause --change CHANGE --until-event EVENT` | hold until EVENT (`on-base:REF`, `archived:CHANGE`, ...); the watch lifts it when the event happens |
| `claim --branch lane/X CHANGE...` / `release --branch lane/X CHANGE...` | keep the loop off a change a lane runs, from any checkout; a running loop starts no further task of it, and the claim prints the tasks the loop already runs or converged unlanded under "the loop runs these; do not do them" for the brief; the claim lapses when the lane stops; `release --holder lane/X` drops all of one lane's |
| `resume --change CHANGE` | lift that change's hold; the plain `resume` leaves it |
| `hold CHANGE... --reason TEXT --by orchestrator` | hold changes in git (`hold:` in each `.openspec.yaml`, one commit for all; one unknown change refuses all): every host that reads the base keeps off it, and a loop running it stops before its next turn; use `pause --change` when it must stop on this machine now; never for a change a lane runs (take `claim --branch lane/X CHANGE`) |
| `unhold CHANGE... --by orchestrator` | lift the `hold:` you set, one commit for all; one whose hold_by field is person or absent is the person's to lift, and `resume --change` never lifts a file hold |
| `{hold: R}` / `{skip: R}` on a task line | a person's marker: a hold keeps that task and every later one from running, a skip passes over that task alone; the change ends waiting. Never add or remove one in a lane or a loop diff |
| `deploy --staging` | deploy the stable base head to staging out of turn |
| `escalate ITEM --reason TEXT` | send an item to the person; use it when the item turns out to be product or escalation |
| `comment CHANGE TEXT` | a finding on a landed change; it becomes a follow-up draft |
| `plan CHANGE --note TEXT` | send a running change back to its planner at the next task boundary |
| `tune KNOB VALUE --reason TEXT` | move a knob within its bounds |
| `ledger put KIND KEY TEXT [--rev R]` / `ledger done KIND KEY` | record a lane, merge, decision or plan step in the step of the act; `--rev` on a key that exists |
| `handoff --reason R --next TEXT` | write your `next:` plan entry and print the `state-hash:` and the `resume:` line (`references/handoff.md`) |
| `gc` (after `gc --dry-run`) | remove worktrees and branches of ended runs |
| `stop --loop RUN [--reason TEXT]` | stop one live loop's unit now, never by hand with systemctl or kill; its worktree and commits stay, it ends stopped, not orphaned, and the loop host keeps its claim on the change |
| `stop --loop RUN --release` | the same, and the claim is dropped so the watch may start the change again from the run's branch |
| `stop --loop RUN --hold CHANGE --release` | hand the change back to be worked outside the loop: the `change:` hold keeps the watch off it until `resume --change CHANGE` |
| `run CHANGE --detach --from RUN` | continue a run `gc` reports as interrupted |

## The person's (never call on your own)

`accept`, `reject`, `seen`, `resume --scr`, `resume --budget`,
`resume --rule NAME`, `run --spend-reserve`, `scr revert ID --note TEXT`,
setting `limits`. The loop runs `watch` as a service; you do not call it.

## Mix commands you run yourself

| Command | Use it for |
|---|---|
| `mix gatehouse.openspec.approve CHANGE... [--by orchestrator] --commit` | approval in lane mode |
| `mix gatehouse.openspec.roadmap --json` | the roadmap in lane mode |
| `mix gatehouse.openspec.status` | change status and its findings |
| `mix gatehouse.openspec.check` | every OpenSpec process check |
| `mix gatehouse.openspec.ids` | requirement id collisions |
| `mix gatehouse.openspec.renumber CHANGE` | moves a draft change's ids another change or a spec holds to reserved ones, in the change and the branch's files; writes, never commits |
| `mix gatehouse.openspec.id_next` | the next free requirement id of a capability, for a draft you write |
| `mix gatehouse.brief --change CHANGE` | a lane's brief |
| `mix gatehouse.handback` | trial merge of one lane with the base and whole-tree checks, when it lands alone |
| `mix lagrange.ship BRANCH...` | land each finished lane that merges and compiles at once; queue the prepush after, never wait on it; the platform's own, a product runs `mix gatehouse.hotfix.land BRANCH...` |
| `mix gatehouse.hotfix.land [--dry-run] [--run-tests]` | land the checked-out fix on `main` in minutes, the default route of `references/playbooks.md`, "Hotfixes"; never a plain `git push` |
| `mix lagrange.land BRANCH... --name NAME` | land a batch of finished lanes: merge in a `land/` tree, one prepush, print the push; the platform's own, a product runs `mix gatehouse.hotfix.land BRANCH...` |
| `mix gatehouse.openspec.task_commit CHANGE --ticked` | a lane's one commit at its end, of every task the staged `tasks.md` ticks (`CHANGE TASK`: one task, the runner's shape and a lane's checkpoint) |
| `mix precommit` | the one gate of a lane, run once on the head when its tasks are committed; a lane task commit runs only the guards, and an orchestrator commit runs it in the `pre-commit` hook on the staged tree, reusing step passes by key |
| `mix check` | the whole-tree proof the check host runs after each move of main, never before a landing |
| `lagrange-prepush [--supersede] [REPO] BRANCH [SHA]` on the loop host | one prepush runs per repository and branch: a start of a sibling sha is refused with exit 2 naming the live run, `--supersede` cancels it, and a start of a sha already queued or running attaches to it (`deployment/FR-393`) |
| `lagrange-prepush --attach [REPO] BRANCH`, `--wait SHA` | reattach to the newest run of a branch, or wait on a run again after a lost wait; a killed waiter leaves the run alone, and `--wait` can repeat (`deployment/FR-394`) |
| `mix gatehouse.heavy cancel ID [--note TEXT]` | stop your own heavy run by the id `enqueue` printed: a queued one before it starts, a running one with every process it started, exit 130; an ended run is refused. Never `pkill` or `killall` a run by name |
| `mix gatehouse.metrics [--repo PATH]...` | the weekly report: cost, speed and quality against their targets; each `MISSED` becomes a lane or a person item |
| `mix gatehouse.debt [--json]`, `mix gatehouse.debt due [--write]` | the debt ledger: entries by origin, cost per metric, the budget, the expired entries and the 7- and 28-day trend; `due` lists what is due and `--write` drafts `pay-the-debt-due-<date>` at `priority: 0` for your approval |
| `mix host.status` | staging host state |
| `openspec validate CHANGE --strict` | a draft you wrote |

`mix host.deploy` and `mix host.rollback` are the runner's for staging and
the person's for production. You never run them against production.

## Person steps

- A step only a person runs (a protected path's commit, a granted push)
  is a runbook, not a shell script: one check, commit, merge, push,
  prepush, approve or instruct step per line. `mix gatehouse.person
  RUNBOOK` runs it and stops at the first failure; a second run skips
  what is done.
- A decision of the person is a runbook too, never a shell file:
  `approve CHANGE...` takes them all in one commit, an instruct step
  records their word. Run `mix gatehouse.person RUNBOOK --dry-run` first and
  hand it over only when that exits 0. (advisory: no gate reads a hand-over)
- With the seat's runner (`mix gatehouse.person queue install`, once):
  `mix gatehouse.person queue add RUNBOOK`, then
  `mix gatehouse.person queue approve NAME` when a standing grant covers
  it. The runner runs it once; read `mix gatehouse.person queue status`
  and `done/SEQ-NAME/output.log`. An agent or runner cannot approve.

## One command per act

The orchestrator writes no script for an act it repeats (owner
2026-12-21): a recurring act is one platform command below, and an act
with no command is a lane on the platform that adds it to the existing
mechanism, never a script in a home directory. A one-off read stays a
single command in the chat; a script that wraps mix, git, psql or
systemctl for a recurring act is the finding to fix.

| Act | Command |
|---|---|
| start a lane on a change | `mix gatehouse.lane.new NAME --change CHANGE [--after PRED]`: claims the change, fetches the base, clones deps and build; `--after PRED` starts a continuation at `lane/PRED`'s pushed tip while main does not hold it |
| land handed-back lanes | the steward, with `lane_reports:` in the host profile: each `NAME-DONE SHA` report goes through `mix lagrange.ship lane/NAME` (a product: `mix gatehouse.hotfix.land lane/NAME`), a first conflict relaunches the lane once by `lane_launch:` of the host profile, anything else opens `lane_land:NAME`; by hand `mix lagrange.ship lane/A lane/B ...` |
| land a single fix | `mix gatehouse.hotfix.land` |
| land a batch of finished lane branches, conflicts skipped and named | `mix gatehouse.hotfix.land BRANCH...` from a clean clone |
| land converged loop runs | nothing: the land queue lands each converged task; `status` lists unlanded hand-back branches and the watch raises `handback:BRANCH` after 30 minutes |
| tick: what needs attention | `brief --orchestrator`, `status`, `inbox --for orchestrator --wait SECONDS`; an item closes once handled, so the inbox is the memory of handled reports (`lane_land:`, `lane_failed:` for a `NAME-FAILED` report, `lane_killed:` for a lane the host keeps killing, `handback:`, `runtime-lag`) |
| tasks closed since a commit | `mix gatehouse.openspec.closed FROM [--to REF]`, each task once by change and id |
| the loop's output per hour or week | `status`, `vitals --week W`, `metrics --weeks N --json` |
| move the loop's runtime to newer Lagrange | the watch's pin raise for lagrange, `platform/FR-317` (the pin goes to green, else main, through the land queue); the watch then moves its unit to a runtime copy of the new pin and raises `runtime-lag` while they differ |
| answer, resume, continue a run | `answer RUN TEXT --by orchestrator`, `run CHANGE --detach --from RUN` |
| keep the loop off a lane's change | `claim --branch lane/X CHANGE`, `release --holder lane/X` |
| approve drafts | `approve CHANGE... --by orchestrator` |
| a person's step | `mix gatehouse.person queue add RUNBOOK` |
| clean worktrees and branches | `gc`, `mix gatehouse.lane.done PATH`, `mix gatehouse.lanes.prune` |
| the loop's commands outside the MCP server | `mix lagrange.loop COMMAND` in the product's checkout, the watch's environment from its unit |
