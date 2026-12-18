## Evidence

Read on 178 on 2026-12-18 at about 12:10Z from `mix lagrange.loop status`, `mix lagrange.loop inbox` and the loop store's `task_runs` and `events` tables (the run and item ids are in the proposal). The code paths: `packages/lagrange_loop/lib/lagrange/loop/delivery.ex` (`failed/4` reopened the ask to the person at the third failure and retried at once), `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (`orphans/3` set `harness` only for a lapsed key), `packages/lagrange_loop/lib/lagrange/loop/reap.ex` (`orphaned_event/1` read one event with no order), `packages/lagrange_loop/lib/lagrange/loop/blocked.ex` (`hold/1` held only the two waits), `packages/lagrange_loop/lib/lagrange/loop/preflight.ex` (`mutants/1` was a refusal reason), `packages/lagrange_loop/lib/lagrange/loop/limits.ex` (memory slots from `MemoryMax` over `run_memory`, never `MemoryCurrent`) and `packages/gatehouse/priv/githooks/pre-push` (no remote check).

## Decisions

- Delivery: the existing three tries stay; a backoff is added from the second counted failure (the first retry stays at once, so a transient end costs no wait), and the third failure adds one orchestrator item to the reopened ask. Failures the host caused already count towards no try (`waits: true`).
- Orphans: a host end is `Crashes.unit_class/2` `platform` (OOM kill, signal); the existing `harness` flag of `coding-loop/FR-10174` carries it, so no new counter. The reap read the first `orphaned` event of a loop with no order; it reads the newest.
- Asks: the harness route applies only to `spec_contradiction` and `product_question`; the kinds that protect a person always ask (the user rule). The causes are matched as words (`slot`, `seat`, `deps`, `template`, `compil*`) in the note's text, `on` and evidence; the hold reuses `env:` holds and `Blocked.env_limit/0` of `coding-loop/FR-10018`.
- Preflight: the mutate finding moves from the refusal reasons to `Preflight.warnings/1`, kept as one `notice` item per change.
- Memory: `Limits.slice_slots/3` reads `MemoryMax` and `MemoryCurrent` of `lagrange-runs.slice` and bounds both the start room and the delivery room; no unit setting changes, so nothing converges.
- GitHub: the hook matches the pushed URL `$2` on `github.com` before any check; GitLab and the host mirrors are checked as before.
- Hand-backs (4.1) wait for lgcheckscope-1218's scope option, which this change reuses rather than duplicates.

## Forward review

### Related changes

`requeue-a-gate-the-harness-failed` (lane lgfinish-1218) owns the gate verdict's harness class, slot warm and heal and seed permissions; this change touches none of them. `judge-what-a-change-touches` (lane lgcheckscope-1218) owns `openspec.check` scope, which task 4.1 reuses. `alert-an-undelivered-answer-and-a-slow-watch-tick` covers the alert on an answer not delivered; this change adds the backoff and the third-try item.

### Options

Two-way door: each part is a clause or a function, removed by a revert. For deliveries, an unbounded retry would hide a broken run and a reopen to the person asks the wrong addressee; a bounded retry with a backoff, then the orchestrator, was taken. For memory, a fixed per-unit figure misses large runs; the slice's measured mean is used, floored by `run_memory`.

### Load and time budget

Two `systemctl show` calls per watch tick for the slice; one events read per decided item, which the delivery pass already makes. No new process.

### Complexity

One function each in `Lagrange.Loop.Delivery`, `Lagrange.Loop.Blocked`, `Lagrange.Loop.Limits` and `Lagrange.Loop.Preflight`; two private functions in the runner; three changed lines in the watch.

### Resource bounds

The delivery events read is keyed by run, item and decision; the env hold count is `Ash.count` keyed by repo, change and task; no unbounded read is added.

### Recursion and re-entry

A harness hold lifts and retries on the next pass; the third hold alerts once per key. A delivery retried three times stops and alerts once per run.

### Failure and degraded mode

A slice with no bound in bytes, or a `systemctl` that does not answer, bounds nothing and the old limit holds. A failed alert leaves the reopened ask, as before.

### Security and tenancy

No new input crosses a trust boundary. A note that protects a person (data loss, money, security, tenant isolation, irreversible) is never rerouted. The GitHub skip only drops checks the owner waived for that remote.

### Public interface

New public functions: `Lagrange.Loop.Delivery.due?/3`, `Lagrange.Loop.Blocked.harness_cause/1`, `Lagrange.Loop.Limits.slice_slots/3`, `Lagrange.Loop.Preflight.warnings/1`. New item keys: `harness:delivery:RUN8`, `harness:CHANGE:TASK:CAUSE`, `preflight:mutate:CHANGE`.

### Observability

Each fault leaves an item for the orchestrator (`harness:` or `preflight:`), and a harness hold is a `verdict` event with `blocked_kind` `environment`, counted by `mix lagrange.loop metrics`.

### Second and third step

Task 4.1, the steward landing hand-backs. Then a delivery room reserved ahead of new starts, if deliveries keep starving behind long loops.
