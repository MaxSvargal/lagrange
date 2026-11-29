## Context

`Inbox.alert/3` calls `notify/3` once, when the item opens; with `on_wait`
unset nothing leaves the host. The idle digest (`coding-loop/FR-025`) is
keyed `digest:<commit>` and is sent once per base commit. The red-verdict
alarm sends through the command `LAGRANGE_REACT_ALERT` names
(`idle_red_alarm.ex:140-160`), with three tries and backoff.

## Goals / Non-Goals

**Goals:** no orchestrator or person item waits past its age unsent; a
host with no channel says so.

**Non-Goals:** a new channel; answering.

## Decisions

- **D1. Age, not idleness, raises an item.** The pass runs each tick over
  open items addressed to the orchestrator or a person. *Alternative:*
  extend the idle digest. Rejected: the digest is once per commit, and an
  item that blocks the base from moving never gets a second one.
- **D2. Both channels, recorded.** The pass calls `notify/3` and the
  `LAGRANGE_REACT_ALERT` command; each send is an event keyed by item and
  send number, so a watch restart does not send twice.
- **D3. Health items at once.** A stall, an idle seat or a parked failure
  is raised at its first tick (`escalate_minutes` 0 for the kind); an ask
  waits `escalate_minutes`, so a quick answer is not paged.
- **D4. Unrouted is a warning, not a failure.** With neither channel set,
  the event `alert_unrouted` is recorded once per item and `status` warns.

## Risks / Trade-offs

- [A noisy page for a standing ask] -> the repeat is every 4 hours, and a
  steward rule that answers the ask closes it.
- [The alert command fails] -> the existing retry; the failure is an event
  and the item is sent again at its next repeat.

## Migration Plan

Lands with defaults; the first tick raises every item already past its
age, once. Rollback: `escalate_minutes: -1` disables the pass.

## Open Questions

- Should a person's item and an orchestrator's item share one threshold?
  Recommended: one, 60 minutes, with health items at once; split later if
  the metric shows pages that nobody needed.

## Reuse record

- `Lagrange.Loop.Inbox.notify/3` and its `on_wait` events.
- The `LAGRANGE_REACT_ALERT` sender of `Lagrange.Loop.IdleRedAlarm`.
- The brief's item list.
- Considered and not used: the idle digest; see D1.

## Forward review

### Related changes

- `give-every-failed-loop-a-retry-or-a-question` and
  `flag-a-wait-that-can-never-resolve`: their items reach a person
  through this pass. Neither is required.
- `notice-a-loop-host-idle-behind-asks`: raises one item when the host is
  idle; this pass raises any item by age.

### Options

Two-way door: settings and events.

### Load and time budget

One read of open items per tick, a handful of rows; one command per send.

### Complexity

O(open items) per tick.

### Resource bounds

At most one send per item per `escalate_repeat_hours`.

### Recursion and re-entry

None: sending does not open items.

### Failure and degraded mode

A failed send is an event and is retried at the next repeat; with no
channel, `alert_unrouted` and a `status` warning.

### Security and tenancy

The alert carries the item's text and recommended answer, which the inbox
already holds; no secret is added.

### Public interface

Settings `escalate_minutes`, `escalate_repeat_hours`; event
`alert_unrouted`; `metrics` columns. Compatible.

### Observability

`metrics` ask age p50 and max; `status` oldest item age.

### Second and third step

A per-person channel when the inbox has more than one person.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:44-48,349-365,399-427`,
`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:140-160`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:115`.
