# Tools and commands

The loop's MCP server is `mix lagrange.loop mcp`, registered in the chat's
MCP settings under the name `lagrange-loop`, usually over SSH to the
loop's machine:

```
claude mcp add lagrange-loop -- ssh HOST 'cd /srv/PRODUCT && mix lagrange.loop mcp'
```

Each tool is one `mix lagrange.loop` command, named `mcp__lagrange-loop__<command>`,
taking the command line's arguments. Below, calls are written in command
line form. While a chat is connected the loop counts an orchestrator as
present; agents the loop runs never get these tools.

With no server connected but the loop installed in the product
(`Mix.Tasks.Lagrange.Loop` loads), run the same commands locally on the
command line, `mix lagrange.loop` followed by the command and its
arguments. The loop then runs the same way it does on its machine.

`--by orchestrator` goes on every deciding command you call on your own:
`answer`, `approve`, `priority`, `pause`, `resume`, `deploy`, `escalate`,
`accept`, `reject`. Drop it only when you relay the operator's own words
or the operator named the act. `accept` and `reject` are the person's
even then: relay them only with the operator's explicit words.

## Read

| Command | Use it for |
|---|---|
| `status` | loops, runs, holds, inbox, budget and pace, knobs, live sessions' peak context and budget left, orchestrator presence |
| `inbox --for orchestrator` / `inbox --for person` / `inbox --wait SECONDS` | items waiting on a decision, with reason and evidence path; `--wait` returns when one opens |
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
decided itself; read them in your review beside the open asks.

| Row | Written when |
|---|---|
| `rule_answer` | a rule merged a base conflict a tool resolves (lock file, merge driver); `answered_by` names the rule |
| `standing_decided` | the product's `loop: [standing:]` setting decided an ask: `setting: overflow` split a task into the listed `subtasks` with the summed `estimate`; `setting: base_moved` had an agent resolve and commit a base conflict in the listed `paths` at `merge`; `decided_by` is `standing` |

## Decide (yours, with `--by orchestrator`)

| Command | When |
|---|---|
| `answer RUN TEXT` | an orchestrator item you can answer from the evidence (a park, a twice-rejected request, a plan finding, an overflow left open) |
| `approve CHANGE...` | a person's draft that validates and needs no person; it runs `mix gatehouse.openspec.approve --commit` |
| `priority CHANGE N` (N as none clears it) | order of startable changes |
| `pause LOOP` / `pause --all` / `pause --staging` | stop starts on a loop, the machine, or staging deploys |
| `resume LOOP` / `resume --all` / `resume --staging` | lift a hold you set, or the staging hold once its cause is fixed |
| `deploy --staging` | deploy the stable base head to staging out of turn |
| `escalate ITEM --reason TEXT` | send an item to the person; use it when the item turns out to be product or escalation |
| `comment CHANGE TEXT` | a finding on a landed change; it becomes a follow-up draft |
| `plan CHANGE --note TEXT` | send a running change back to its planner at the next task boundary |
| `tune KNOB VALUE --reason TEXT` | move a knob within its bounds |
| `gc` (after `gc --dry-run`) | remove worktrees and branches of ended runs |
| `stop LOOP` | end a loop's process after the step in progress; prefer `pause` |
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
| `mix gatehouse.openspec.id_next` | the next free requirement id of a capability, for a draft you write |
| `mix gatehouse.brief --change CHANGE` | a lane's brief |
| `mix gatehouse.handback` | trial merge of one lane with the base and whole-tree checks, when it lands alone |
| `mix lagrange.land BRANCH... --name NAME` | land a batch of finished lanes: merge in a `land/` tree, one prepush, print the push |
| `mix gatehouse.openspec.task_commit CHANGE TASK` | the one task commit shape the runner writes; a lane commits each task with it |
| `mix precommit` | the commit gate, after each task |
| `mix prepush` | the whole-tree gate, before a merge into the base |
| `lagrange-prepush [--supersede] [REPO] BRANCH [SHA]` on the loop host | one prepush runs per repository and branch: a start of a sibling sha is refused with exit 2 naming the live run, `--supersede` cancels it, and a start of a sha already queued or running attaches to it (`deployment/FR-393`) |
| `lagrange-prepush --attach [REPO] BRANCH`, `--wait SHA` | reattach to the newest run of a branch, or wait on a run again after a lost wait; a killed waiter leaves the run alone, and `--wait` can repeat (`deployment/FR-394`) |
| `mix gatehouse.heavy cancel ID [--note TEXT]` | end a queued heavy run before it starts, exit 130; a running or ended run is refused |
| `mix gatehouse.metrics [--repo PATH]...` | the weekly report: cost, speed and quality against their targets; each `MISSED` becomes a lane or a person item |
| `mix host.status` | staging host state |
| `openspec validate CHANGE --strict` | a draft you wrote |

`mix host.deploy` and `mix host.rollback` are the runner's for staging and
the person's for production. You never run them against production.
