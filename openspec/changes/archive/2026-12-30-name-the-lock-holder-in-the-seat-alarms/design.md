## Context

See proposal.md, Why. The watch already writes one waiting line per approved change that does not start, naming the lock and its holder.

## Decisions

- **D1. Parse the lines the watch writes.** The holder is read from "waiting on <lock> held by <holder>[ for change <change>]"; no new field on the decision. *Alternative:* carry the holder as data in the decision. Rejected: two writers of one fact; the line is already what `status` shows.
- **D2. One holder, the one most changes wait on.** Ties go to the first by name, so the item text is stable across ticks and `Inbox.revise` does not churn.

## Forward review

### Related changes

- `claim-only-what-a-change-writes` (`coding-loop/FR-10155`): the claim cause this change reads.
- `alert-a-seat-under-ninety-percent-busy` (`coding-loop/FR-2132`): the seat-busy item this change extends.

### Options

Two-way door: the holder is text and data on an existing item.

### Load and time budget

One regex per waiting line per watch tick.

### Complexity

One public function and one text helper in `Lagrange.Loop.Seat`.

### Resource bounds

Bounded by the waiting lines of one tick; at most three locks in the text.

### Recursion and re-entry

None.

### Failure and degraded mode

A line that does not parse names no holder; the item reads as before.

### Security and tenancy

None: the holder is a change id or a loop path already shown by `status`.

### Public interface

`Seat.holder/1`; `Seat.busy_item/4` takes the waiting lines as an optional fourth argument.

### Observability

The seat items' reason and `data["holder"]`.

### Second and third step

Let the steward propose the act on a holder that most changes wait on for an hour.
