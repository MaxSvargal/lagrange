## Context

`coding-loop/FR-153` makes the hand-back a file the lane's state writes,
so a refused call loses nothing. `coding-loop/FR-495` (`mix
gatehouse.lane.push`) prints that record's block after the push. The
queue, today the bridge's `trainq.sh add BRANCH --rehearse ... --repo
...`, takes its options from the orchestrator, who reads them from the
lane's report text.

## Evidence

dev1, 2026-11-26: `grep -l 'trainq.sh add' ~/lanes/*.md` lists 24 of 96
reports; `grep -l supersed ~/lanes/*.md` lists 23. The rules file every
lane reads (`~/lanes/rules-1125.txt`) tells a lane to queue "with
`bash ~/orch/trainq.sh add BRANCH --rehearse \"<the changes the step
names>\"`" and to write the push and the queue line in the report
before its DONE line: the fields exist, as prose. The bridge's events
log records 62 `SUPERSEDED` lines by hand (design of
`supersede-queued-ancestors-and-lift-holds-when-their-cause-lands`).

## Decisions

**D1. One section, set by notes.** The lane already appends notes with
`mix gatehouse.lane.note`; four more kinds set the section, so a lane
needs no new command and a refused call loses nothing.

**D2. The lander checks the tip itself.** The record's `tip` is a claim;
the lander reads the remote before it queues, so a stale record cannot
queue an unpushed head.

## Risks

- A lane that fills `queue` wrongly is queued wrongly: the options are
  the same the orchestrator types today, now visible in one file.
