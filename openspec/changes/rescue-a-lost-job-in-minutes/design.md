## Decisions

- **D1. Renew, then shorten.** `Lagrange.Platform.JobKeeper` runs after Oban
  and, each minute, reads `Oban.check_all_queues/1` and sets `attempted_at`
  to now on the executing jobs this node runs. It does nothing while the
  node runs none. A failed write is logged and retried next minute.
- **D2. Two hours bounds a renewal.** The keeper remembers when it first
  saw each job. A job it has renewed for two hours is renewed no more and
  is rescued as today. A restarted keeper starts the count again.
- **D3. Ten minutes exactly, from decision 1.3.** A nine-minute window would
  hold the ten-minute promise with the rescuer's minute; the operator's
  brief says ten.
- **Rejected: a window alone** (above). **Rejected: a liveness column**: a
  migration for a fact Oban already holds. **Rejected: splitting the
  jobs here**: product flow steps stay out of reach.

`attempted_at` is read by `Lagrange.Engine.Flow.Resume` (jobs attempted
before this boot): a renewed job has a later `attempted_at`, so a job of
another live node is not resumed twice. The engine's timeline shows the
last renewal as a job's start; it is a figure for people to read.

### Enforcement

The window and the keeper are one supervisor child; the scenarios are its
tests.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Engine.StageLeases` | the model: a holder renews what it runs; not reused, since its rows are the engine's and a kernel module may not name it |
| `Oban.check_all_queues/1` | reused: the ids this node runs |
| `Oban.Plugins.Lifeline` | kept, with the new window |
| `Lagrange.Tenancy.FairEngine.rescue_jobs/3` | rejected as host: it has no view of the node that holds a job |

## Risks / Trade-offs

- The first deploy runs the old release, which renews nothing, beside the
  new one. The old node drains its jobs within 60 s, and only a job over
  ten minutes old at that moment is exposed. The last deploy of the old
  shape is the one to run outside a long build.
