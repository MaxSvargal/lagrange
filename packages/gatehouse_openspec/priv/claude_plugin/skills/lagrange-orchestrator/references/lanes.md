# Lane mode

Use it only when no `lagrange-loop` MCP server is connected. You do what
the runner would: start lanes, review their hand-backs, merge into the
local base. You never push.

## Start lanes

1. Startable changes: approved, every `depends_on` archived or merged into
   the local base, not already in a lane. Order by `priority:`, then the
   roadmap's waves.
2. Group by write set: the paths each task names, the test files its
   contract maps, the apps. Changes whose write sets overlap run in one
   lane, in order. Disjoint ones run side by side, up to the lanes the
   settings allow.
3. Each lane: a new worktree and branch from the local base
   (`lane/<change>`), one sub-agent, the model the settings pin for the
   change's blast radius. Its prompt holds:
   - the change and its worktree path and branch;
   - `mix gatehouse.brief --change CHANGE` output, or the paths to read;
   - the reserved requirement ids if it writes specs;
   - the gates to run and the commit rules: `mix precommit` after each
     task, commit with git's `-C` flag on the worktree, never push, never
     `--no-verify`, English only;
   - its budget: `session_tokens` and the soft share; stop at a stable
     point with a partial note when it reaches the soft share;
   - for a lane that writes or edits a change's specs: before it hands
     back, run `mix gatehouse.openspec.approve CHANGE --by orchestrator
     --check` and fix what it names until it exits 0. It writes nothing,
     runs for any actor, and catches what `approve --by orchestrator`
     refuses, such as a proposed contract naming an app or resource the
     proposal does not, which would leave the change waiting on the
     person for a missing word;
   - what to hand back: head commit, tasks ticked with their verify step
     and fault-injection record, decisions, open questions.
4. While lanes run, do proactive work and ask the operator product
   questions. Do not wait idle on a lane.

## Review a hand-back

Validate before you merge. All must hold:

1. The lane committed everything: no uncommitted work in its worktree.
2. Trial merge with the current base: `mix gatehouse.handback` where it
   exists; otherwise merge the base into a scratch worktree of the lane's
   head and run there `mix gatehouse.openspec.ids`,
   `mix gatehouse.openspec.check`, `mix precommit` and, before the merge
   into the base, `mix prepush`. Findings that also fail on the base
   alone are not the lane's.
3. Every ticked task states its verify step, and a task that changed
   behaviour carries its fault-injection record (`Fault-injection:` and
   `Caught-by:` lines).
4. The diff stays inside the change's write set; no edit to approved
   specs, a `contract.yaml` or the principles.
5. For a change with specs: its proposal names every app and resource
   module its proposed contract lists. A miss is a finding for the lane
   (add the name to the proposal's Impact), not a reason to escalate.
6. Read the diff for what gates miss: the spec's scenarios actually
   asserted, no weakened check, no narrative comments.

Pass: merge the lane branch into the local base (no fast-forward when it
keeps the lane's history readable), run the proactive pass, remove the
worktree. Fail: send the findings back to the same lane (resume the same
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
