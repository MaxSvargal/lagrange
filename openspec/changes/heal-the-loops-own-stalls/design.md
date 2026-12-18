## Evidence

The proposal's list, read on 178 on 2026-12-18 from `mix lagrange.loop status`, `inbox` and the loop store's `task_runs` and `events`.

## Decisions

- Delivery: the existing three tries stay; a backoff is added from the second counted failure (the first retry stays at once, so a transient end costs no wait), and the third failure adds one orchestrator item to the reopened ask. Failures the host caused already count towards no try (`waits: true`).
- Orphans: a host end is `Crashes.unit_class/2` `platform` (OOM kill, signal); the existing `harness` flag of `coding-loop/FR-10174` carries it, so no new counter. The reap read the first `orphaned` event of a loop with no order; it reads the newest.
- Asks: the harness route applies only to `spec_contradiction` and `product_question`; the kinds that protect a person always ask (the user rule). The causes are matched as words (`slot`, `seat`, `deps`, `template`, `compil*`) in the note's text, `on` and evidence; the hold reuses `env:` holds and `Blocked.env_limit/0` of `coding-loop/FR-10018`.
- Preflight: the mutate finding moves from the refusal reasons to `Preflight.warnings/1`, kept as one `notice` item per change.
- Memory: `Limits.slice_slots/3` reads `MemoryMax` and `MemoryCurrent` of `lagrange-runs.slice` and bounds both the start room and the delivery room; no unit setting changes, so nothing converges.
- GitHub: the hook matches the pushed URL `$2` on `github.com` before any check; GitLab and the host mirrors are checked as before.
- Hand-backs (4.1) wait for lgcheckscope-1218's scope option, which this change reuses rather than duplicates.
