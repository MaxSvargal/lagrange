## Why

A lane's hand-back record (`coding-loop/FR-153`, `lagrange/handback.json`
written by `Gatehouse.LaneReport`, `packages/gatehouse/lib/gatehouse/lane_report.ex:104`)
holds the change, the branch, the head, the commits, the tasks, the ids,
the verdicts and the notes. It holds nothing the queue needs: whether the
lane ended done or failed and why, the tip that was pushed and checked on
the remote, the person accept scripts still pending, the arguments the
queue takes (rehearse and approve lists, priority, repository), and the
entries the branch replaces. So every orchestrator copies them out of
prose: 24 of the 96 lane reports under `~/lanes` on dev1 (2026-11-26)
carry a hand-written `trainq.sh add` line, 23 name what they supersede
in text, and the queue's 62 hand supersedes of two days
(`supersede-queued-ancestors-and-lift-holds-when-their-cause-lands`,
design.md, Evidence) start from those texts.

## What Changes

- **The hand-back record has a `landing` section (`coding-loop/FR-955`).**
  `mix gatehouse.lane.report` writes `status` (`done` or `failed` with its
  cause), `tip` (the head the push gave and the sha `git ls-remote`
  read back), `accept` (the paths of person accept scripts the lane
  prepared and their state), `queue` (the lander's enqueue options:
  change, rehearse, approve, priority, repository) and `supersedes` (the
  branches or entries it replaces). `mix gatehouse.lane.note` sets them
  with the kinds `status`, `accept`, `queue` and `supersedes`.
- **The lander queues from the record.** `mix gatehouse.land enqueue
  --from-handback PATH` reads the section, refuses a `failed` status or a
  tip the remote does not hold, and queues with the recorded options;
  each superseded entry goes through `coding-loop/FR-953`.

## Non-Goals

- What a lane reports in prose: the report keeps its notes.
- Running accept scripts: a person runs them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-955` (added); it extends the record of
  `coding-loop/FR-153`.

## Impact

- gatehouse: `Gatehouse.LaneReport` (the section and note kinds).
- gatehouse_openspec: `Gatehouse.OpenSpec.Land.enqueue/3`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`) and
  its mix task, the `--from-handback` option.

## Metric

MEASURED baseline: 24 hand-written queue lines and 23 prose supersede
lists in 96 lane reports on dev1; 62 hand supersedes in two days.
Target: a lane that ends with the section filled is queued by one
command with no option typed, and over three days no queue entry's
options differ from its record. Gate minutes saved: none directly; it
removes the hand step between a lane's end and its queue entry, where
wrong `--rehearse` lists held trains (`HELD` events of the bridge). The
gate proves it: task 2.1 compares three days of entries with their
records; falsified by one entry queued by hand from a lane whose record
had the section.
