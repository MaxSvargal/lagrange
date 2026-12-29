## Decisions

- **One push with one lease per ref.** `git push` takes many refspecs and many `--force-with-lease`; it is not atomic here, so a claim that another holder moved is refused alone and the others are refreshed. The claims are read once, as today.
- **Targets repeat, options do not.** `resume --change A --change B`, `answer RUN RUN TEXT`, `decide ITEM ITEM ANSWER`, `release A B`. One VM, one store, one outcome line per target; the exit is non-zero when any target was refused, after all were tried.
- **The check-in reads records, it asks no host.** `main` and the roll-out come from the mirrors and the self converge's record, staging from the last verdict row of the deploy, the full check from the verdict stream, the hand-backs from `Lagrange.Loop.LaneReports`, the items from the store with a filter in the query. The lane queue is a file named in the host settings. A source that is not set up is left out; one that cannot be read is named.
- **Dead holders are one line with their count**; `--json` keeps the rows.
- **Loops are filtered in the database.** `checkin` reads the table whole today.
- **The class of a failure looks at the withdrawal event**, in `Lagrange.Loop.Failures.class/1`, where host causes are read already.

## Forward review

### Related changes

- `check-in-the-orchestrator-in-one-command` (`coding-loop/FR-2037`): extended, its sections stay.
- `retry-machine-faults-without-a-person` (`coding-loop/FR-10469`) withdraws a run whose hold is read again; `coding-loop/FR-12413` counts that end rightly.
- `compose-the-watch-tick-from-declared-passes` moves the passes of the tick; `Claims.tend/2` keeps its signature.
- `serve-the-loop-to-the-orchestrator-from-its-host` will serve the same report from a running VM.

### Options

Two-way door: each part can be removed alone. A `tick` command beside `checkin` was the other option; two commands would answer the same question and drift.

### Load and time budget

One push in place of 130 per tick, target under 10 s for the claims. A check-in in under 10 s on the loop host once the build is current.

### Complexity

One function in `IdClaims`, repeated switches in the task module, new sections in `Checkin`, one clause in `Failures`.

### Resource bounds

The refspecs of a push go in groups of 200. Each check-in section prints at most 20 rows and says how many it left out.

### Recursion and re-entry

Two ticks at once meet the leases: the second refresh is refused per claim and read again on the next tick.

### Failure and degraded mode

A push that fails as a whole leaves the claims as they were, which hold for hours. An unreadable source is one line of the check-in, never its end.

### Security and tenancy

The verbs keep the rights they check today, per target. The check-in prints no command line and no secret. No tenant data is involved.

### Public interface

`mix lagrange.loop checkin`, `resume --change A --change B`, `answer RUN... TEXT`, `decide ITEM... ANSWER`, `release CHANGE...`, and the host setting that names the lane queue file.

### Observability

One line per target and per section; the tick's `hottest frame` alert shows the gain.

### Second and third step

None planned.
