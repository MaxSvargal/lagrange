## Context

The orchestrator's lane start today: a brief from a template, `scp` to the account's directory, `ssh -f ACCOUNT@host nohup claude -p "$(cat brief)" --model M > NAME.log` (`~/orch/stewardize-in/launch-lane.sh`). Its waiter greps `hit your` in each lane log every two minutes (`~/orch/stewardize-in/wait4.sh`). The loop's own turns go through `Lagrange.Loop.Accounts` and `Lagrange.Loop.LimitHold`; lane agents do not.

## Evidence

MEASURED 2026-11-25 by lane stewardize-1125 (report `~/orch/stewardize-1125.md`):

- dev2 lane logs since 2026-11-22: 206; 14 end in "You've hit your 5-hour limit" (diskrole, derive1, ciroute, derive2, autoloop, kitfin, derive3, kitmove, draftfix, trainfix among them).
- Decision rows since 2026-11-22 (classifier `~/orch/stewardize-work/classify.pl`): lane launch 26 (11, 2, 8, 5 per day); the orchestrator's own count 34 launches and 9 account-limit moves.
- The rule as applied: start on the account whose lanes are fewer and that is not at its limit ("no-local-agents: all agents on dev1/dev2; dev1 at 5h limit, its 3 tasks moved to dev2"); a lane hit by the limit is relaunched on the other account from its brief with "continue from the branch".

## Decisions

### D1. One count for lanes and turns

A lane agent takes the same account budget a loop turn does; counting them apart is how the 14 refusals happened. `Accounts` counts recorded lanes whose host process is alive.

### D2. The move restarts, it does not resume

The CLI session of the held account cannot be continued from another account. The new start reads the same brief plus a note with the branch tip and the report's lines so far; the lane protocol already makes a lane resume from its branch.

### D3. Two moves, then a person

Both accounts held means a waiting lane is cheaper than a third start; the item names the reset times.

Owner approval: the owner approved this draft on 2026-11-25 (in chat: "Approve all 6"). Handover order of the six drafts is 1, 2, 3, 6, 4, 5, each step one day in shadow (`coding-loop/FR-497`) before its grant is written to the host policy.

## Risks / Trade-offs

- A lane restarted mid-task may redo a step; its commits are on the branch, so the redo is bounded by one task.
- The steward spends the owner's tokens on lanes; the `lane_start` grant and the steward's daily caps bound it.
