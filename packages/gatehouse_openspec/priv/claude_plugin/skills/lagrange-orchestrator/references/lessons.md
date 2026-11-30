# Lessons

What earlier orchestrators learned at a cost. Each lesson is a rule, the
failure it prevents, and how to apply it. Read this file at the start of a
session; the rules in `SKILL.md` win where they say more. How a new lesson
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
   `SKILL.md`, "Delivery and effect".
   Why: landed speed-ups sat for days on hosts still pinned to an old
   platform while the orchestrator tuned seats, floors and ceilings on the
   symptoms.
   How: after a landing that changes a role, a gate or a host knob, compare
   each host's pin and deployed command with main, and name the expected
   number with a check time.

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
    How: brief "finish all tasks, run the gate once, hand back once".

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
    How: merge-tree first; a conflict gets one agent who merges it. (advisory: an orchestrator practice, kept by review and not scanned)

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
    How: before you write a brief, ask for the simplest rule that gives the
    person's outcome, and delete code rather than add it. A fix is done when
    its effect shows on the real host (lesson 2).

22. **Work belongs to the loop, not to an agent account.** Any signed-in
    account must be able to continue any unfinished session, worktree or
    claim.
    Why: work tied to one account stood still when that account was held
    or out of quota, and the orchestrator blamed accounts for limits that
    were configuration.
    How: never park work because its account is unavailable; hand it to
    another account and fix any place that ties work to one. The platform
    change is the follow-up of lane lgacctany-1129. (advisory: an orchestrator practice, kept by review and not scanned)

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
