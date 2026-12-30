# Lane mode

Use it only while no `lagrange-loop` MCP server is connected and
`Mix.Tasks.Lagrange.Loop` does not load in the product; once the loop
loads, run `mix lagrange.loop` instead. Lane mode emulates the runner:
you start lanes, review their hand-backs and land them leaving the
records the runner leaves (`coding-loop/FR-145`), so switching to the
runner changes nothing a reviewer reads. You never push a lane branch by hand: each lane ends with `mix gatehouse.lane.push`, the requested push of its own branch to `server`.

## Start lanes

1. Startable changes: approved, every `depends_on` archived or merged into
   the local base, not already in a lane. Order by `priority:`, then the
   roadmap's waves.
2. Group by write set: the paths each task names, the test files its
   contract maps, the apps. Changes whose write sets overlap run in one
   lane, in order. Disjoint ones run side by side, up to the lanes the
   settings allow.
3. Before a lane, run `mix gatehouse.disk prepush`; on status 75 wait
   and start nothing until it exits 0. Each lane: a new worktree and
   branch from the local base (`loop/CHANGE/lane-N`, N counting from 1
   per change), made only by `mix gatehouse.lane.new CHANGE-lane-N --base
   BASE --branch loop/CHANGE/lane-N`, which clones the build so the
   lane compiles no dependency again, never a worktree made with git
   directly; a continuation of a lane not yet on main takes `--after PRED`,
   which starts it at `lane/PRED`'s pushed tip, never a base set by hand; one sub-agent, the model the
   settings pin for the change's blast radius. Its prompt is fields,
   not instructions, in this order: (advisory: lane creation order of the orchestrator)
   - the skill invocation line, if the role has a skill;
   - `role` (coder for a lane), `change`, the worktree path and branch;
   - `tasks`: the task ids of this lane's batch; never one that `gatehouse.lane.new --change` or
     `mix lagrange.loop claim --branch` lists under "the loop runs these; do
     not do them": copy that list into the brief as it is (`coding-loop/FR-241`);
   - `budget`: `session_tokens`, the soft share point, turns;
   - the stop rules, one line each: commit each task, stop at a stable
     point at the soft share, end with the hand-back;
   - the escalation rule: a question the files cannot answer goes into
     the hand-back, never to a person directly; (advisory: a lane brief field, no gate reads a brief)
   - the tool list;
   - the push: the lane finishes with `mix gatehouse.handback --cheap`, then
     `mix gatehouse.lane.push`, the requested push of its branch to `server`;
   - the line "Follow `lagrange-lane-protocol`.";
   - then the data: the brief, `mix gatehouse.brief --change CHANGE`
     output; the previous hand-back when you resume; the reserved
     requirement ids if it writes specs.
   The rules (git, commits, gates, text, budget, hand-back format) live
   in `lagrange-lane-protocol`; do not restate them in the prompt.
   A requirement whose subject is a gate, a ratchet or ceiling row, a hook
   or the machinery that runs them goes under `specs/gates/`, one about
   determinism or isolation under `specs/test-isolation/`, and one about
   the kit or its fixtures under `specs/test-kit/`, each with an id from
   `mix gatehouse.openspec.id_next` for that capability. The loop's
   requirements go under `landing`, `coder-sessions`, `loop-watch`,
   `loop-resources`, `staging-deploy` or `skill-install`; spec checks
   under `spec-process`; derived tests, mutation runs, the failure
   journal and the boundary compiler under `derived-tests`,
   `mutation-testing`, `gate-lessons` and `boundary-compiler`; host
   rules under `host-hardening`, `host-backup` or `loop-host`.
4. While lanes run, do proactive work and ask the operator product
   questions. Do not wait idle on a lane.

## Review a hand-back

When a lane's agent ends, read its report first, whether its final
message holds a hand-back or not: `mix gatehouse.lane.report PATH`
(`--json` for a script). It is derived from git and the verdict record
and holds the notes the lane wrote as it went, so a lane whose last call
was refused lost nothing. The final message's hand-back is a summary of
it. Never resume a lane to obtain its report; resume a lane only to send
it findings or a task.

A lane that ran `mix gatehouse.lane.push` is pushed: the report's head is the pushed head, and a lane whose command refused names the fix in its notes or final message.

Review and route each hand-back with the `lagrange-reviewer` skill: its
deterministic checks first (committed work, the verdict record,
protected paths, task records, named apps), then the judgement against the specs, then its
route table (`lagrange-reviewer`, "4. Route"): back to the same lane,
one question to the person for an escalation item, or land.

A hand-back lands only when at least these hold: the lane's work is
committed, the trial merge with the base and the whole-tree checks are
green, every ticked task states its verify step and, for behaviour, its
`Fault-injection:` and `Caught-by:` lines, and the change's ids are free
of collisions (`mix gatehouse.openspec.ids`).

With `lane_reports:` in the host profile the steward does this for you:
a report ending `NAME-DONE SHA` goes through
`mix lagrange.ship lane/NAME` (a product: `mix gatehouse.hotfix.land lane/NAME`),
and one ending `NAME-FAILED REASON` opens `lane_failed:NAME` in the inbox.
A lane that still works is offered too: the committed tip that ticks a new
task ships by its id, the lane goes on, and `NAME.offered` holds the outcome.
A lane the host killed before it wrote a marker is started again by
`NAME.launch` in the worktree it had, once per kill; after two such starts in
six hours it opens `lane_killed:NAME` instead (`coding-loop/FR-12441`).
A lane whose agent ended on a lost connection or an API error goes on the same
way once the model answers; until then one item `lanes_cut` names the lanes
(`coding-loop/FR-12472`). Both need a command that starts a lane and a `NAME.task`
the steward's group may write. The command is `lane_launch:` in the host profile, a
program and its arguments that gets the lane's name last (`coding-loop/FR-12475`);
`NAME.launch`, the arguments of a `mix` command, goes first for its lane.
The landing runs apart from the pass, in a systemd unit for each repository of
the policy (`coding-loop/FR-12474`); by hand
`mix lagrange.loop steward --land --repo REPO`.
Never land hand-backs with a script of your own (`references/tools.md`,
"One command per act").

Pass: land it at once with
`mix lagrange.ship BRANCH...` (a product: `mix gatehouse.hotfix.land BRANCH...`): each lane that
merges and compiles lands on `main`, and one prepush of the last head is
queued after it, never waited on (`coding-loop/FR-256`). A `doubled:` line names a
task the landed branch did that `main` had landed first: keep `main`'s,
drop the branch's copy in a follow-up commit and note it in the lane's
report (`coding-loop/FR-241`). A lane
that lands alone follows `lagrange-reviewer/references/landing.md` step
by step: the archive commit on the lane's branch, the rebase, the finish
gate, one merge commit naming the change, the verdict record entry and
the review note marked `"driver": "lane"`. Then run the proactive pass
and remove the lane with `mix gatehouse.lane.done PATH` (it removes the
worktree and branch only once the branch is on `origin/main`, names any
uncommitted path it keeps, and never forces), then run
`mix gatehouse.lanes.prune` to free the other finished ones. Never remove a
worktree with git directly. Never a plain merge of the lane branch.

Batches stay small and separable (operator, 2026-12-03, translated: "I
approve, apply everything now", on landing lanes one at a time instead
of through big integration branches):

- A batch holds at most four lanes, each with its own green `precommit`
  and `mix gatehouse.handback --cheap`. Never merge a lane that is itself an
  accumulation of other branches (hundreds of commits off main) into a
  batch: land it alone first, or split it. (advisory: batch composition is the orchestrator's)
- A red batch prepush is bisected at once: land the lanes the red does
  not touch, send the red lane back. Never fix reds of several lanes
  inside one integration branch. (advisory: bisecting a red batch is the orchestrator's)
- Before any remote run (`mix gatehouse.remote`, a lane gate, a train),
  run the precommit gate and `mix gatehouse.handback --cheap` on the same tree.
  A one-second red never costs a twenty-minute round on the check host. (advisory: run order of the orchestrator)
- A hotfix or integration prepush runs with keep-going, so one run names
  every red.

Fail: send the findings back to the same lane (resume the same
sub-agent so it keeps its context); spawn a fresh lane only when the
resume fails. A finding that is a product question goes to the operator.

## Lane hygiene

- One writer per branch. After a resume, check the branch head before
  acting on a completion notice.
- A lane near its context limit is resumed with a message, not replaced.
- Keep lanes' draft ids apart: give each lane its own reserved range, or
  let the trial merge renumber a draft's colliding ids.
- Record every lane decision you made in the change's design or in your
  commit message, not only in chat.
