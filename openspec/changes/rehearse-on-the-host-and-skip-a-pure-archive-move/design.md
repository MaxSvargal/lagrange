## Context

`mix lagrange.loop rehearse CHANGE...` runs the preflight and the
rehearsal in the local loop database. The preflight's migration step uses
`lock_timeout_ms: div(@rehearsal_ms, 2)` and reports a lock as a reason.
`--on HOST` runs the same rehearsal over SSH and writes the record it
returns (`rehearse-a-change-on-the-loop-host`, approved, its FR-473 and
FR-474). `Ops.LoopRehearsal.pending/2` names the changes whose record
names another tree once the diff touches an accounting file, archived
ones included, and `recorded/3` falls back to the newest archived
`rehearsal.txt`, so archived records are judged by the step.

## Goals / Non-Goals

**Goals:** no hand rerun for a lock; no rewrite of a record whose change
only moved. **Non-Goals:** those of the proposal.

## Decisions

**D1. Only a lock falls back.** The preflight tags a finding `:lock` when
Postgres answered `lock_not_available` (SQLSTATE 55P03). `rehearse` reruns
on the handback host only when every finding of a change is `:lock`; any
other finding stays a local failure, so a real defect is not hidden on
another machine.

**D2. The host is the handback host.** `handback: [host:, path:]` already
names the loop host's checkout; no new host setting. `loop:
[rehearse_on: :handback]` skips the local attempt. Without a handback
host the command fails naming the lock and `--on HOST`.

**D3. A pure move is a rename with similarity 100.** `git diff
--find-renames=100%` over the fork lists `R100` entries. A change is a
pure move when every path of `openspec/changes/NAME/` in the diff is an
`R100` into one `openspec/changes/archive/????-??-??-NAME/` and its
record's `outcome:` is `converged`. Such a change is left out of the
named set and the step prints one line for it. Any `M`, `A` or lower
similarity inside the archived directory makes it judged.

## Risks / Trade-offs

- [Host rehearsal is slower] -> it runs only on a lock, which today
  costs a person's retry anyway.
- [A pure move hides a stale record] -> the record was converged on the
  tree it names and the move changes no byte of the change; code changes
  of the train are judged through the changes that touch them.

## Reuse record

- `--on HOST` of `coding-loop/FR-473`: reused for the fallback.
- `handback:` settings of `.gatehouse.exs`: reused, no new host key.
- `Ops.LoopRehearsal.pending/2` and `Base.changes/2`: extended, not copied.

## Forward review

### Related changes

- `rehearse-a-change-on-the-loop-host` (depends: `--on HOST`).
- `derive-gate-records-on-the-proven-tree` (FR-389 S4: an archived change with no record is rehearsed; unchanged).
- `fix-five-loop-gaps-found-on-1120` (FR-608 missing records; unchanged).
- `keep-rehearsal-runs-out-of-the-loop-database` (would remove the lock cause; this change is the bridge).

### Options

Two-way door: a fallback and a selection filter, both removable.
Rejected: skip archived changes entirely (the step must judge an edited archived record).

### Load and time budget

A host rehearsal takes the host's turn; at most one per locked change.

### Complexity

One finding tag and one filter over the diff's rename entries.

### Resource bounds

At most one SSH rehearsal per change per command.

### Recursion and re-entry

None: the host run does not fall back again.

### Failure and degraded mode

Host unreachable: the command fails naming the lock, the host and the
SSH error.

### Security and tenancy

n/a: same SSH path as `--on HOST`.

### Public interface

`loop: [rehearse_on: :handback]` setting; the fallback line.

### Observability

"rehearse: local loop database locked (TABLE); rehearsing NAME on HOST"
and "loop.rehearsal: NAME archived by a pure move, its record is not
judged again".

### Second and third step

Once `keep-rehearsal-runs-out-of-the-loop-database` lands the fallback
fires rarely and can stay as a guard.
