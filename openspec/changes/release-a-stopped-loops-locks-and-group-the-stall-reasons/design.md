## Context

The watch's start rule (`Lagrange.Loop.Watch.decide/2`) refuses a change whose
claim overlaps a standing claim (`coding-loop/FR-403`). The standing claims
include the watch's own claim on a change whose newest code loop was stopped:
`claimed/4` keeps it, and the change waits on it (`coding-loop/FR-395`,
`coding-loop/FR-397`). The lapse rules (`coding-loop/FR-344`,
`coding-loop/FR-611` and the `gone` holder) never end that claim, because its
holder is the live watch.

## Evidence

- `/home/gate/loops/resher/openspec/changes/` holds 208 entries, among them
  `20-add-cash-and-income-expense-ledgers`. Its loop branches sit under
  `refs/loop-attic/loop/20-add-cash-and-income-expense-ledgers/` (read from
  `/home/gate/loops/resher/.git/packed-refs`): no live loop runs it.
- `/srv/git/resher.git/refs/claims/` was empty at 06:09Z, so the claim was gone
  by then. The 04:00Z waits name the path lock of `lib` for that change.
- With the fix reverted, the test of `coding-loop/FR-10008/S1` fails on the base
  shape: D waits on `the path lock of lib held by loop:<root> on <host> for
  change c`.

## Goals / Non-Goals

Goal: no change waits on a lock that no running work holds, and a stall says
why it stalls. Non-goal: ending the kept claim, which is the person's hold on
the stopped change.

## Decisions

- **D1. Unlock rather than release.** The kept claim is refreshed with no locks,
  so the stopped change stays off, as `coding-loop/FR-397` requires, while its
  paths are free. Rewriting the claim ref, rather than filtering in the watch,
  also frees the paths for lanes and other hosts that read the ref
  (`Claims.check/3`). Alternative: drop the claim; rejected because it would
  restart a change a person stopped.
- **D2. Unlock before reading.** `Claims.tend/2` takes `:unlock` and runs before
  `Claims.live/2` in the same tick, so the tick that finds the kept claim starts
  the changes it held.
- **D3. Group by reason, top 10.** 198 lines in a journal hide the cause; the
  most frequent reason first shows it in one line. The `stall` item keeps the
  full list.

## Forward review

### Related changes

Searched 2026-12-12 with `mix gatehouse.openspec.related "stopped loop kept
claim path lock stall idle reasons"`. The hits are `coding-loop/FR-402` and
`coding-loop/FR-403` (unchanged, read here), `claim-no-path-lock-on-a-union-merge-file`
(draft; which files get a lock, not who holds one),
`make-the-lane-gate-claim-lock-race-free` and
`hand-a-claim-to-its-holders-descendant-branch` (approved; lane claims, not
the watch's kept one), and `notice-a-loop-host-idle-behind-asks` (approved; the
`host_idle` item, not the `stall` warning). None frees a stopped loop's locks.

### Options

Two-way door: about 30 lines, reverted by one commit. Criteria in order: (1) no
change waits on a lock no running work holds; (2) the stopped change stays off;
(3) lines added.

| Option | Cost now | Risk | Lines |
|---|---|---|---|
| A. Refresh the kept claim with no locks (D1) | one option on `tend/2` | the stopped branch may meet a sibling's edits at landing | about 10 |
| B. Drop the kept claim | none | restarts a change a person stopped (breaks `coding-loop/FR-397`) | about 5 |
| C. Filter kept claims' locks in the watch only | one filter | lanes and other hosts still wait on the ref's locks | about 5 |
| Choice: A | as A | as A | about 10 |

### Load and time budget

One extra read of the code loops per tick (it was read only when claims
stood), and no new git call: the refresh `tend/2` already made now writes an
empty lock list.

### Complexity

Linear in the claims and the waiting changes; the grouping sorts at most the
waiting changes once per opened `stall` item.

### Resource bounds

The warning holds at most 12 lines, whatever the number of waiting changes.

### Recursion and re-entry

None: `tend/2` runs once per tick and writes only the watch's own claims.

### Failure and degraded mode

A remote that does not answer leaves the claim as it was, and the reading of
live claims then gives none, as before. A failed refresh is retried on the
next tick.

### Security and tenancy

No new input; the claims stay on the repository's own remote.

### Public interface

`Lagrange.Loop.Claims.tend/2` takes `:unlock`; nothing else changes.

### Observability

The stall warning names the grouped reasons; `status` still lists the kept
claim, and the stopped change still waits naming `release --force`.

### Second and third step

Once the kept claim holds no lock, a later change may lapse it after
`claim_lapse_hours` with no person.

## Risks / Trade-offs

- [A person resumes the stopped change by `release --force`] -> the next start
  claims it again with its full locks (`claim_line`).
- [Two changes touch the same files, one stopped mid-work] -> the other may now
  change those files. The stopped branch merges or rebases later, as with any
  two lanes on disjoint claims. That beats a host idle for hours.
