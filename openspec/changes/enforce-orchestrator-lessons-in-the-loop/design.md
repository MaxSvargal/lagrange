## Context

One orchestrator's memory held 61 notes. A triage sorted them into lessons
to teach, rules already in code or specs, host or owner facts, and four
rules that code should hold so that no orchestrator has to remember them.
This change takes those four.

## Evidence

- Holds: a register of an orchestrator's holds and claims listed a pause
  placed at load 133 and lifted at load 7, hours late, because the pause
  carried no condition. The shipped skill rule
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/holds.md:11`)
  came from that incident; nothing checks it.
- Background ceiling: over two days of loop transcripts, 315 commands were
  stopped at their background time limit. Separately, a print-mode lane
  ended with "Background tasks still running 10m after the last turn ...
  stopping them" and wrote no report. Lanes started by hand since then
  set the ceiling in their launch line; the loop's layer sets only the Bash
  timeouts (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:139`).
- Bridges: a plan kept as prose lost four planned lanes for about nine
  hours; the plan-items record that followed it
  (`openspec/changes/keep-the-orchestrators-plan-in-the-loop/proposal.md:27`)
  takes a bridge as free text.
- Silent writers: an orchestrator read rows of another session, which had
  been off for days, as a live peer and left that session's changes and a
  staging hold unowned until the owner said so.

## Decisions

- D1. `--lift` is free text, not parsed: the event form already exists
  (`coding-loop/FR-906`) for conditions code can check; words cover the
  rest and make the hold readable.
- D2. The ceiling goes into the settings layer, not into each launcher, so
  the loop's sessions and a future lane start (`coding-loop/FR-830`) share
  it.
- D3. 24 hours is the silent threshold: the longest owner-away period in
  the evidence was under a day of orchestrator silence while it ran.

## Risks / Trade-offs

- A refused orchestrator pause costs one retry with the flag; the refusal
  names it.
- An agent that leaves a background job forever now holds its session
  open; the loop's turn wall still bounds it.
