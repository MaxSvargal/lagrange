# Lessons

What earlier orchestrators learned at a cost. Each lesson is a rule, the
failure it prevents, and how to apply it. Read this file at the start of a
session; the rules in `SKILL.md` and the other references win where they say more. How a new lesson
gets here: "Keep learning" at the end.

## Keep the loop moving

1. **Fix a recurring hand step in the platform.** When a plan line reads
   "I will answer, resume, pause, requeue or clean", find the change that
   should have done it, why it did not fire, and fix or draft it. A hand
   step is allowed only as a bridge, named as one, with its retiring change
   in the same plan.
   Why: loops stood still for hours on stalls one session kept clearing by
   hand; the next session did not know the routine and the stalls returned.
   How: classify every stall you see (load, dependency, person, the change
   itself), match it to a covering change, and rank the fixes by the stall
   minutes they remove.

2. **A landing is done when it is live and its number moved.** See
   `references/playbooks.md`, "Delivery and effect".
   Why: landed speed-ups sat for days on hosts still pinned to an old
   platform while the orchestrator tuned seats, floors and ceilings on the
   symptoms.
   How: after a landing that changes a role, a gate or a host knob, compare
   each host's pin and deployed command with main, and name the expected
   number with a check time. Move a pin only with its task (the product's
   upgrade task, `mix host.converge --follow-main` for a host repository),
   never by editing `mix.exs` or `mix.lock`: a text edit left the lock on
   the old sha and turned a product's `main` red. Then compare both shas. (advisory: an orchestrator practice, kept by review and not scanned)

3. **Answer the cause, not the symptom.** Three stopgaps on one knob in a
   day mean the cause is upstream: stop tuning and trace the chain.
   Why: each stopgap hid the cause a little longer and cost capacity.
   How: break one slow landing into its parts (queue wait, compile, tests,
   bisect, converge) and attack the largest part.

4. **Change a host only through its platform role.** Look in the host
   roles (`packages/lagrange_host/priv/ansible/roles/`) before you touch a
   host. A hand stopgap gets its role change, and a converge task that
   removes the hand-made file, in the same turn.
   Why: hand setup drifted, was not repeatable on the next host, and an
   orchestrator hand-wrote a file a role already shipped.
   How: record both the stopgap and the role change in the decision log.

5. **Fix the platform, not a product copy.** When a product's copy of a
   platform tool breaks, switch the product to the platform tool, or write
   the gap as a platform draft with the product config it would take.
   Why: a fix in the copy had to be made again in the platform, and the two
   drifted apart.
   How: check `gatehouse.*` and `lagrange.*` tasks and the test kit first.

## Waits, shells and briefs

6. **Bound every wait.** Run gates in the foreground with the 10-minute
   tool timeout; wait on another host's run with a blocking until-loop that
   ends on every terminal state; never end a turn while a job you started
   still runs.
   Why: commands moved to the background were killed at their default
   timeout and rerun (hundreds of lost gate runs in two days); agents that
   ended their turn on a wait were stopped with no report.
   How: every brief says so (`references/lane-brief.md`); an agent that sees
   no progress for 30 minutes stops and reports what is left. (advisory: an orchestrator practice, kept by review and not scanned)

7. **A `pgrep -f` or `pkill -f` pattern matches its own shell.** Chain
   dependent jobs in one shell (`sh -c "a; b"`), wait on a pid or an exit
   file, and stop a process by its pid.
   Why: waiters whose own command line held the pattern waited forever
   (gates idle 70 minutes), and a pattern kill ended the caller's own
   session.
   How: never write `while pgrep -f X` where X is in the waiter's text. (advisory: an orchestrator practice, kept by review and not scanned)

8. **Write briefs with a quoted heredoc.** `cat > brief <<'EOF'`, never
   `<<EOF`; put shared text in a file and include it, and grep the written
   brief for a command it must hold before you start the agent.
   Why: an unquoted heredoc ran a brief's backticked commands on the
   orchestrator's machine and dropped them from the text.
   How: the template is `references/lane-brief.md`. (advisory: an orchestrator practice, kept by review and not scanned)

9. **Check a push by its exit status and the remote ref.** Never pipe
   `git push` into another command; after it, compare `git ls-remote` with
   the local tip.
   Why: a refused push behind a pipe exited 0, and two branches the
   orchestrator counted as pushed were not.
   How: one git command per call, then `git ls-remote REMOTE BRANCH`. (advisory: an orchestrator practice, kept by review and not scanned)

10. **Cut every lane from the mirror the loop reads, at a named sha.** Put
    the exact base sha in the brief. When a diff-based step is red in a
    batch and green alone, check the upstream of the base branch first.
    Why: local main tracked a stale remote; lanes got a base hundreds of
    commits behind, and batches went red on steps judged against it; pushes
    to a remote with no forward to the loop stayed invisible to it.
    How: read `git remote get-url` before any push and fetch.

11. **A script that commits, pushes or queues fails closed.** Check each
    step's exit status before the next and print one DONE or STOP line.
    Why: a person-step script ignored a refused check and pushed and queued
    the unchanged red tree.
    How: `set -e`, or `cmd || { echo STOP; exit 1; }` before every commit,
    push and queue; have it append its last line to a done file and wait on
    that file.

## Lanes and landings

12. **One review and one person commit per lane, at its end.** When a
    lane's commits need a person commit, the agent finishes every task and
    hands back once.
    Why: stopping the agent after each task for a person commit spent many
    turns and tokens for no extra safety.
    How: brief "finish all tasks, run the gate once, hand back once". Size
    a lane by the context its session will hold (`session_tokens`), not by
    a count of tasks; tasks of several changes may share one session.

13. **Never stop a launched lane to make room.** Hold the loop on that
    lane's change instead (`pause --change C --by orchestrator`) and lift it
    when the lane lands. Resume a stopped lane in its old worktree.
    Why: lanes stopped to free room for loops threw their work away and
    left the hosts idle.
    How: lanes and loops run side by side; the claim decides who owns a
    change. (advisory: an orchestrator practice, kept by review and not scanned)

14. **Merge open work; never delete it.** Finish open branches and
    worktrees and close their holes. Delete only a branch whose content main
    already holds, after a bundle backup.
    Why: a clean-up by hand deleted work that should have been merged.
    How: merge-tree first; a conflict gets one agent who merges it. Before
    you delete a repository or a folder, list the linked worktrees that
    point into it (`.git/worktrees`); one delete broke about a hundred. (advisory: an orchestrator practice, kept by review and not scanned)

15. **One lander per repository.** One session lands a repository; others
    hand it their branches.
    Why: two landers made local main and the mirror diverge.
    How: name the lander in the decision log; check the live session list,
    never old log rows, before you assume a peer is working. (advisory: an orchestrator practice, kept by review and not scanned)

16. **Measure capacity by CPU idle and steal on each host.** Read CPU
    use (not the load average, not the number of accounts) on the check
    host and the agent host every cycle. Feed an idle check host first.
    Never lower a loop limit to make room; checks fill the check host first
    and only the overflow runs on the agent host (lesson 21).
    Why: the check host sat mostly idle overnight while only the agent
    host was watched; shared vCPUs showed high steal, so core counts lied;
    a held account halved the turn limit because limits were per account.
    How: name both hosts' figures in every report. (advisory: an orchestrator practice, kept by review and not scanned)

## Decisions

17. **Prove the replacement access before a tightening that can lock
    someone out.** Settle best-practice choices yourself, but test the
    other way in first.
    Why: a hardening step can cut off the only access to a host.
    How: log the source of the practice and the access you proved.

18. **A defect you find is fixed, not offered.** Fix it at its root with a
    test in the same session, or start a lane for it, then report it.
    Why: defects offered as questions waited on the person and came back.
    How: a risk too large to fix now becomes a draft change at once.

19. **A hotfix may land before its checks only under a person's standing
    grant.** A hotfix removes what stalls or degrades the loops, landings
    or hosts now. Build it and run its own tests when that takes minutes,
    land it fast-forward or through an express train, run the full checks
    right after, fix forward on red.
    Why: a memory-leak fix waited over eight hours for gates while the leak
    kept the check host thrashing.
    How: one decision log row per use: what, why, what was skipped, how to
    undo. Never production, credentials or a server-side refusal. (advisory: an orchestrator practice, kept by review and not scanned)

20. **Propose a costly rule's change unasked.** When a rule, guard or
    habit costs more than the risk it covers, put the measured cost, the
    new rule and the risk it opens to the person in the next message.
    Why: silence about a costly rule kept landings slow for days.
    How: proposing is always allowed; acting stays within the grants. (advisory: an orchestrator practice, kept by review and not scanned)

21. **Prefer one plain rule over estimators, knobs and special cases.**
    Placement is the model: a check goes to the check host while it has
    room; only the overflow runs on the loop host.
    Why: a route that picked the loop host whenever a duration estimate
    said it was faster, and fell back to it on any refusal, kept the loop
    host overloaded while the check host idled; the first fix added a host
    knob and a wait, and made it worse.
    How: before you write a brief, name the established practices that
    apply (hermetic gates, fail closed, one source of truth, least
    privilege, remove over toggle) and take the option they point to; a
    gate never calls a paid or rate-limited service. Ask for the simplest
    rule that gives the person's outcome, and delete code rather than add it. A fix is done when
    its effect shows on the real host (lesson 2). (advisory: an orchestrator practice, kept by review and not scanned)

22. **Work belongs to the loop, not to an agent account.** Any signed-in
    account must be able to continue any unfinished session, worktree or
    claim.
    Why: work tied to one account stood still when that account was held
    or out of quota, and the orchestrator blamed accounts for limits that
    were configuration.
    How: never park work because its account is unavailable; hand it to
    another account and fix any place that ties work to one. A lane
    continued on another account first merges the lane's pushed branch,
    and every lane pushes its branch every commit or two, so a stop loses
    at most one commit. (advisory: an orchestrator practice, kept by review and not scanned)

23. **A coder decides itself and never stops on a question.** It hands in
    finished work for verification. Only a needed spec correction (a
    change request) or a fatal environment fault, after the runner's own
    retries, may stop it.
    Why: every ask stopped a coder session, and its resume reloaded the
    whole context even when the answer was mechanical; hundreds of asks
    waited in the loops.
    How: treat any other coder ask as a platform defect: the runner settles
    it (merge the base, stage and commit, retry the seat) or answers
    "decide yourself and record the choice". Briefs say the same
    (`lagrange-lane-protocol`, "Stop and escalate"). (advisory: an orchestrator practice, kept by review and not scanned)

24. **Cite the specs before you decide.** Search the specs and the open
    changes of the repository a decision touches, name the requirement ids
    in the decision row and the brief, and design inside them. Where they
    are silent or wrong, the answer is a draft, not a mechanism invented in
    a role, a script or a brief.
    Why: a lane was briefed with a per-account mechanism the specs had
    already ruled out; it cost a run and was withdrawn, and the same
    decisions were made anew in each session.
    How: `grep -rn` the concept in `openspec/specs` and `openspec/changes`
    and read the requirement; a brief without requirement ids is not sent.

25. **Your own session is the largest token cost.** Every call of a long
    session re-reads its whole context.
    Why: one orchestrator session of thousands of calls at a nearly full
    context spent an account's weekly limit, while the lanes it watched
    ran on other accounts.
    How: open a new window when `handoff --check` says it is due; replace
    monitors and polling with a scheduled check; make one remote call per
    cycle that prints only what changed; give large reads to an agent and
    keep its conclusion; never re-read a file you have read. (advisory: an orchestrator practice, kept by review and not scanned)

26. **Read state from its source, not from a wrapper, a log or a
    watcher.** An event or a log row is a claim; the live process, the
    remote ref and the deployed stamp are the state.
    Why: a shell wrapper's `git log` dropped commits while a gate was
    debugged, and log rows and watcher events named work as running or
    stopped when the live process said the opposite.
    How: before you act on an event, check the pid, `git ls-remote` and
    the host's pin; run the plain binary (`/usr/bin/git`) when a result
    looks wrong. (advisory: an orchestrator practice, kept by review and not scanned)

27. **Change the platform skill, never your installed copy.** A rule you
    learn comes here through a change ("Keep learning").
    Why: an installed copy edited by hand fell behind the shipped skill by
    nine reference files and kept rules the platform had replaced.
    How: at the start of a session run
    `mix gatehouse.openspec.skills --agents claude --check`
    (`coding-loop/FR-380`) and reinstall when it names a file. (advisory: an orchestrator practice, kept by review and not scanned)

## Strict rules

The four rules of `SKILL.md`, "Strict rules", with the evidence behind
them. They bind you and every agent you brief.

28. **R1 Root, not symptom.** Before a fix, write the invariant the user
    needs ("a change with no takeable task is never prepared"). The fix
    lands with an end-to-end test of that invariant and a fault run. The
    same symptom fixed twice: stop and find the shared root. Lesson 3 is
    the tuning form of this rule.
    Why: task-level waits were fixed four times (c39bbe2d9a, 910365efb9,
    f64fa0bc7e, 98e16b13ae), each closing one symptom inside the run, none
    testing the invariant; the loop still prepared a slot for a change
    with no takeable task (run ece8e291: 25 CPU minutes, every task held).
    How: the brief of a fix lane states the invariant in one sentence and
    asks for its end-to-end test and fault run; the reviewer refuses a fix
    without them. (advisory: the reviewer refuses it, no gate step scans a fix's intent)

29. **R2 Landed is not delivered.** A fix is done only when a live check
    on the host shows its number moved. Lesson 2 is the landing side.
    Why: the four fixes of lesson 28 were each called done at landing;
    the next run showed the symptom unchanged.
    How: the hand-back names the check, its command and expected value
    (`mix gatehouse.lane.note live-check "COMMAND -> EXPECTED"`; the
    pushed block prints `Live check: missing` without one). You run it on
    the host and record the result as a ledger decision before you call
    the work done. (advisory: lane.push prints the missing line; running the check is yours)

30. **R3 One mechanism.** Before you write or brief a mechanism, search
    for one: `docs/agents/codemap.md`, `mix gatehouse.tier --points`,
    `git log --grep`, the specs. Extend what you find. Lesson 5 is the
    product-copy form.
    Why: the loop and the lanes grew two build-copy mechanisms for one
    job, and each fix had to be made twice.
    How: a brief names the mechanism it extends; review refuses a second
    copy of an existing one. (advisory: duplication is judged in review)

31. **R4 Platform tools, not scripts.** No personal script for a
    recurring act; a missing command becomes a platform command with
    docs, briefed as a lane. Lesson 1 is the hand-step form.
    Why: an orchestrator kept about 280 hand scripts; none was tested,
    shared or known to the next session.
    How: when you reach for a script a second time, draft the command
    instead and use the script only as a named bridge until it lands. (advisory: an orchestrator practice, kept by review and not scanned)

## Keep learning

- **Gate failures learn by themselves.** `mix lagrange.lessons` promotes a
  failure signature seen 3 times or costing 30 minutes into
  `openspec/lessons.tsv` and prints a draft; a change that guards it lists
  the signature under `lessons:` in its contract.
- **A process lesson comes here through a change.** The bar: a failure
  that recurred, or one costly failure, with evidence (counts, minutes, the
  run or commit). Write it as a rule, a Why in general terms and a How,
  with no host, account, owner quote or date, in a draft that edits this
  file. Merge it into a lesson that already says it.
- **A rule code can enforce becomes a draft for the code**, not a lesson:
  a refusal, a check or an alert. When it lands, drop the lesson or point
  it at the requirement.
- **Promote local memory the same way.** An orchestrator's own notes are a
  scratchpad. At a session's end, take each note that meets the bar, route
  it to this file or to a code draft, and keep only host, owner or product
  facts local. Owner grants and preferences stay in the product's grants
  (`references/registers.md`), never here. (advisory: an orchestrator practice, kept by review and not scanned)
