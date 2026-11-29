## Context

`Health.red/3` (`packages/lagrange_loop/lib/lagrange/loop/health.ex:63`)
reads the last `base_red`/`base_green` event and `Status.red_main/1`
(`packages/lagrange_loop/lib/lagrange/loop/status.ex:137`), which reads
`lagrange-green-failed` through `origin` as a local path. The marker is
written by the nightly `lagrange-green` and removed only by its next
pass (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green`).
The host's verdict stream (`Lagrange.Loop.Verdicts`, `deployment/FR-359`)
holds a `green-full` row for each nightly proof with its commit, status
and log, and `Verdicts.latest/3` already picks the newest row of a
commit and gate.

## Goals / Non-Goals

**Goals:** the watch's view of the base follows the nightly verdict;
an unreadable verdict is named; a red item closes once `green` passes
it.

**Non-Goals:** when or where the proof runs; `red_minutes`; the item's
text.

## Decisions

- **D1. Diagnose on dev1 first.** Task 1.1 reads, for each loop root on
  dev1: `git remote get-url origin`, whether the account can read the
  mirror and its marker, the marker's sha and age, the newest
  `green-full` rows of the stream, and the newest `base_*` events. It
  names the cause of the silence since 2026-11-16 under the task. The
  decision of 2026-11-22 makes this a task, not a question.
- **D2. The stream first, the marker as fallback.** The stream is the
  platform's record and reaches a checkout whose `origin` is a URL; the
  marker stays for a host with no stream, so no host loses its red.
- **D3. A verdict for a commit on the base.** The newest `green-full`
  row whose commit is an ancestor of, or equal to, the base head;
  rows of other branches are ignored.
- **D4. `green` past the sha reads as green.** A stale marker or row is
  overruled by `origin/green` at or past its sha
  (`git merge-base --is-ancestor`), so a marker no pass removed cannot
  hold an item open.
- **D5. `base_unknown` is an event, not an item.** It is recorded when
  its reason changes and shown in `status`; an unknown verdict neither
  opens nor closes a red item, so a reading fault never hides a red.

## Risks / Trade-offs

- [The stream and the marker disagree] -> the stream wins (D2), and D4
  overrules either once `green` moves.
- [A large stream read each tick] -> `Verdicts.read/1` reads one file;
  the watch keeps the newest row per commit, and a later change can
  index it if the tick's time shows it (`docs/agents/measurements.md`).

## Migration Plan

The first tick after landing reads the stream; a stale `red_base` item
whose sha `green` has passed closes with a `base_green`. Rollback:
revert; the marker reading returns.

## Open Questions

None; the diagnostic question is task 1.1 by the decision of 2026-11-22.

## Reuse record

- `Lagrange.Loop.Verdicts.read/1`, `finished/1`, `latest/3`
  (`deployment/FR-359`).
- `Lagrange.Loop.Status.red_main/1` (`coding-loop/FR-238`), kept as the
  fallback.
- `Lagrange.Loop.Health.red/3`, `open_red/4`, `record/3`
  (`coding-loop/FR-274`).
- `Lagrange.Loop.Git.run/2` for `merge-base --is-ancestor` and
  `origin/green`; `Lagrange.Loop.Inbox.close/2` for the item.
- `Lagrange.Loop.VerdictReact`, which reads the same rows for its own
  items; considered as the reader and kept separate, since it reacts to
  gate rows, not to the base.

## Forward review

### Related changes

- `act-on-every-red-verdict-at-once`: `Lagrange.Loop.VerdictReact`,
  the same stream, another reader.
- `keep-claims-and-runs-in-step-with-main`: the base the verdict is
  read for.

### Options

No new setting. Two-way door.

### Load and time budget

One read of the stream file and one `merge-base` per tick.

### Complexity

O(stream rows) per tick.

### Resource bounds

One `base_unknown` event per change of reason.

### Recursion and re-entry

n/a.

### Failure and degraded mode

No stream and no marker: `base_unknown` (`coding-loop/FR-747`), and the
loop runs on.

### Security and tenancy

The stream is read as the loop's account, as `VerdictReact` reads it.

### Public interface

The `base_unknown` event and the `status` line; `red_main` in
`status --json` keeps its shape. Compatible.

### Observability

`status` names the verdict's source (stream or marker) on the
`Red main:` line's log; events record each change.

### Second and third step

Once every loop host writes the stream, the marker fallback can be
dropped with a measurement of hosts without one.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/health.ex:55-100`,
`packages/lagrange_loop/lib/lagrange/loop/status.ex:130-150`,
`packages/lagrange_loop/lib/lagrange/loop/verdicts.ex:1-75`.
