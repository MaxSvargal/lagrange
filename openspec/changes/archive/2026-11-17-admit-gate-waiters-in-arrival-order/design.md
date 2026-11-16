## Context

See proposal.md, Why. `hold/3` retries `seize/1` on the ports in a loop; the
queue of `queue-heavy-runs-and-wait-on-them-by-id` (`Gatehouse.HeavyRun.Queue`)
orders tickets by enqueue time under `flock`, and an admitted run still binds
the seat port, so seat freedom on a holder's death stays the kernel's.

## Decisions

- **D1. `hold/3` enqueues, then waits for its ticket.** It writes a ticket for
  its own OS pid and label, and calls `seize/1` only while its ticket is the
  oldest admissible one. Alternative: a longer or randomised retry. Rejected:
  it does not give order.
- **D2. A ticket names a pid; the admitter drops dead ones.** Same liveness
  rule as the queue's `lost` for a dead runner.
- **D3. The nested case is unchanged.** A run inside a seat (`inside?/0`) takes
  no ticket, as today.

## Risks

A ticket directory on a read-only state path: `hold/3` falls back to the
port retry and says so once, so a gate is never refused over its ordering.
