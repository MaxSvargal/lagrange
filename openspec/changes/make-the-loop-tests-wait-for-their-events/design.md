## Context

See proposal.md, Why.

## Evidence

Read on seats, 2026-12-29, one run of the four files as they stood on main and one with the decision printed.

| Test | What it waited for | Kind |
| --- | --- | --- |
| `ProviderLimitsTest`, pause | a start within 5 s; then `Task.shutdown` killed the waiting turn in a query, which closed the test's shared connection, and the next turn found none | load |
| `StopTest`, FR-397 | the unit inactive within 2 s, by the test's own `timeout:` | load, then the fault below |
| `HostParityTest`, two | an answer of `localhost` within 2 s, else `docker compose up` | the seat |
| `StopTest`, FR-396 | nothing: `task 1.1 waits on RUN`, the run `stop` had parked | a fault |
| `RedReuseTest`, two | nothing: the outcome and the prompt that later requirements changed | an old test |

## Decisions

- **D1. The test's own timeout is the one bound.** A turn's start is received without a limit, together with the end of its task, so a turn that dies fails at once with its reason.
- **D2. "It does not start" is read from the turn's looks for a slot**, told by the `sleep:` seam it already has: two looks after the event, then no start in the mailbox.
- **D3. The waiting turn ends itself** between two looks, and the test waits for that exit.
- **D4. The parity profile names the run's own database**, so nothing is probed and no Docker is asked.
- **D5. `Inbox.holding/1` is the waiting runs less those of a stopped loop**, read in both places that ask what a run holds. `Inbox.waiting/1` stays for the readers of asks, so `status` and `answer` show the parked run as before.

## Risks / Trade-offs

- A turn that never starts and never ends costs the test its whole timeout.
- Other loop tests still bound an event by time. They were not named and not seen red.

## Forward review

### Related changes

- `coding-loop/FR-10400` made one answer of which tasks a run can take; this change corrects which runs it reads.

### Options

Two-way door: the change can be taken back by one commit. Ending the parked run in `stop` in place of filtering it would take its ask and its kept commits out of `status`. A longer bound would move the red to a busier hour.

### Load and time budget

One read of the loops of the waiting runs per pick. The pause and lanes tests lose 1.3 s of fixed waiting.

### Complexity

One function in the library; the tests gain a start that knows its turn and one question, `starts?`.

### Resource bounds

The read names the loops of the waiting runs only.

### Recursion and re-entry

None.

### Failure and degraded mode

A change that is held or claimed stays off, by the hold and the claim.

### Security and tenancy

Unchanged: the runs are read by repository.

### Public interface

None.

### Observability

`status` lists the parked run and its ask as before.

### Second and third step

A source rule against a time bound on a loop test's event, once these four have been quiet for a week.
