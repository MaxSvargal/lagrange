## Context

See proposal.md, Why. What the code does today:

**Who sleeps.** `DeriveAvailability` makes a production environment on a paid plan
`:always_running` and everything else `:on_demand` with `idle_timeout_seconds`
(`packages/lagrange_hosting/lib/lagrange/hosting/changes/derive_availability.ex:12`,
`:62-66`, `:75-83`). The platform default timeout is 900 s
(`packages/lagrange_hosting/lib/lagrange/hosting/sandbox.ex:298`). The idle sweep
selects only `:on_demand` rows with a `last_request_at`
(`packages/lagrange_hosting/lib/lagrange/hosting/workers/idle_sandbox_sweep_worker.ex:194`),
ships disabled (`:63-67`), and Axonn's production turns it on
(Axonn: ops/ansible/templates/axonn.env.j2 line 29 and
ops/ansible/inventory/group_vars/all/product.yml line 56). The activity signal is
Caddy's per-hostname counter, scraped every 300 s
(`packages/lagrange_hosting/lib/lagrange/hosting/workers/request_activity_scrape_worker.ex:68`),
so a sandbox stops between its timeout and one interval later. `BootRecovery` brings
back `:always_running` sandboxes after a platform restart
(`packages/lagrange_hosting/lib/lagrange/hosting/boot_recovery.ex:1-40`).

**Room.** On the Axonn production host 12 `:always_running` apps reserve about
3.3 GB of a 5.4 GB sandbox budget (reading supplied by the orchestrator,
2026-11-19). A placement reserves at least 256 MB plus 25 % headroom, and a start
needs a 512 MB allowance
(`packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex:60-62`).

**How a wake works today.** There is no proxy holding the request and no static
copy. Caddy routes only a `:running` sandbox, so a sleeping hostname falls through
to `Lagrange.Hosting.Web.ColdStart`
(`packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex:5-11`). For a
stopped `:on_demand` sandbox it enqueues one `ColdStartWorker` job
(`:150`, `:247-259`) and answers at once with `503`, `Retry-After: 5` and a
branded "Waking up" page that reloads itself every 5 s by meta refresh
(`:50-51`, `:261-265`, `:288-293`, `:319-324`). It never forwards the request
(`:275-282`). The one stored thing it serves is `/robots.txt` from `CrawlerFile`
(`:92-116`).

**What a wake costs.** No measured wake time exists in either repository: no
telemetry event covers it (`packages/lagrange_hosting/lib/lagrange/hosting/telemetry.ex:11-27`
lists none), deployments' `phase_times` cover build and publish only
(`packages/lagrange_hosting/lib/lagrange/hosting/deployment.ex:195`), and the
only number in the history is Axonn's 2026-09 note that a start "can pin a
platform process for 45 seconds" (Axonn:
openspec/changes/archive/2026-09-15-restore-idle-stop/design.md line 128), from
before sandboxes served releases. The path and its bounds:

| Step | Where | Bound |
|---|---|---|
| plug enqueues the job, page answers | `web/cold_start.ex:247` | immediate |
| job waits at the start gate (3 starts per node, memory floor) | `start_gate.ex:28`, `sandbox/FR-313` | slot wait 15 s per check; 5 min under the memory floor |
| placement waits for room on a gateway | `beam/placements.ex:57` | 15 min admission wait |
| sandbox starts, polled for reachability every 100 ms | `packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex:177-195` | 30 s |
| application start queued and awaited | `application_liveness.ex:15-17` | 10 min hold |
| edge route pushed | `workers/cold_start_worker.ex:202-209` (`EdgePush.push`) | one Caddy call |
| visitor's page reloads | `web/cold_start.ex:51` | up to 5 s more |

`Lifecycle.run_transition/4` already writes `duration_ms` for the sandbox start
into the operation log (`packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex:475-482`, `:511-517`), which covers only the
reachability step, not the application answering. Task 2.1 measures p50/p95 from
the first request to the application answering before any timing is promised.

**Snapshot or prerender.** None exists, and no open change in Lagrange or Axonn
proposes one. Searched `openspec/changes`, `openspec/specs`, `docs` and `packages`
of Lagrange and Axonn's `openspec` and `docs` for snapshot, prerender, edge cache
and serving stale pages. The hits are other things: `StoreSnapshot` is a
pre-migration database capture (`packages/lagrange_hosting/lib/lagrange/hosting/store_snapshot.ex`),
Axonn's `capture-a-site-as-a-template` stores per-page snapshots of a third-party
site as design input (Axonn: openspec/changes/archive/2026-10-01-capture-a-site-as-a-template/tasks.md line 47),
and `api.snapshot` is the gate's surface list.

**What others do.** From the vendors' public documentation (not re-checked in
this change): Fly.io stops idle Machines and its proxy holds the request while it
starts one again, with `min_machines_running` to keep some warm; Cloud Run and
Knative scale to zero with an activator that buffers requests, and offer
`min-instances` at a price to avoid cold starts; Heroku's eco dynos sleep after
30 minutes without web traffic while paid dynos never sleep; Render's free web
services spin down after 15 minutes idle and take up to about a minute to come
back, while paid instances stay up. Static and ISR hosts answer from a cached copy
and refresh behind it. Two patterns repeat: what a customer pays for stays warm
unless they choose otherwise for a lower price, and scale-to-zero is paired with a
held request plus something to look at while it wakes.

## Goals / Non-Goals

**Goals:**
- An active user's start always finds room while an idle app holds it.
- A visitor of a sleeping site sees content at once when there is any to show.
- Wake time becomes a measured number.

**Non-Goals:**
- Stopping a paid app while the host has room.
- Personalised content while sleeping, or any proxying of a request body.

## Decisions

### D1. Default sleep for every production app: weighed, not chosen

The owner's literal ask. It frees the most memory: on the Axonn host most of the
3.3 GB. It is rejected as the default, for the user:

- It breaks what paid plans are sold on (`tenancy/FR-012/S1`: a Business
  account's production stays up), a promise to people who already paid.
- The idle signal sees only HTTP requests (`idle_sandbox_sweep_worker.ex:40-46`):
  an app's scheduled jobs, queues and inbound webhooks stop with it. Axonn's
  `answer-form-submissions` already relies on "scheduled work keeps
  `:always_running`" (Axonn: openspec/changes/answer-form-submissions/proposal.md line 66).
- The snapshot covers only anonymous pages; a signed-in customer of a sleeping
  shop gets the waiting page, for an unmeasured wake.

It becomes reasonable once wake p95 is a few seconds and apps declare their
background work. Recorded as the owner's decision (tasks.md 1.1).

### D2. Sleep paid apps only under memory pressure: chosen by the owner

When a start cannot find room, stop the paid `:always_running` sandbox idle longest
(by `last_request_at`, over an hour) instead of making the start wait. This keeps
the promise most of the time and frees room only when needed. Not chosen now:
eviction runs exactly when the host is busiest, so a stopped app's next visitor
pays a wake at the worst time; whom to evict is a fairness rule a paying customer
cannot see or choose; and today's waits are bounded by the start gate
(`sandbox/FR-313`) rather than failing. Switch if: starts wait for memory on a
host more than a few times a day after the opt-in has been offered for a month
(the `[:lagrange, :hosting, :start_gate, :queued]` event with `reason` memory).

**Revision, 2026-11-19.** The owner chose D2 (tasks.md 1.1), with these
terms: on by default, an operator switch at runtime, the lowest plan
first, least recently visited first within a plan, and a start never
refused while a candidate remains. What was built:

- `Lagrange.Hosting.Beam.Eviction` ranks always-running candidates after
  the on-demand ones of `sandbox/FR-325`, by `{plan rank, last visit}`,
  with a 60-minute idle window (`:evict_production_idle_ms`). Free
  production derives to on-demand (`DeriveAvailability`), so it already
  sits in the first tier, before any paid app. The plan rank is the index
  in `Lagrange.Tenancy.Plans.keys/0`, the sold order of `billing/FR-008`.
- The switch is `Gateway.evict_production`, nullable: nil follows
  `config :lagrange_hosting, evict_production_under_pressure:` (env
  `LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE`, true unless `false` or `0`),
  true or false overrides it for that gateway. It is read on every
  eviction, so a change applies to the next start with no restart. Only an
  operator may set it (`set_production_eviction`, `ActorIsOperator`).
  Alternative: an application-env flag alone. Rejected: changing it needs a
  restart, which the owner ruled out.
- The environment keeps `:always_running`. "Evicted" is read from the
  sandbox's latest stop operation record (detail starting `evicted`), so no
  new column marks it. `BootRecovery` skips such a record, and the
  cold-start path already starts a stopped always-running sandbox as an
  owed start (`sandbox/FR-334`).
- Each eviction is an operation record and a log line, and raises no stop
  notification to the owner.

The objections to D2 above stand as its costs: the wake falls at the
busiest moment, so the snapshot (D4, D5) and the held wake (D6) matter more,
not less; and the order is a rule the customer cannot see, kept simple
(plan, then last visit) so support can state it.

### D3. Opt-in "sleep when idle" on the environment, one hour: superseded

A boolean `sleep_when_idle` on `Lagrange.Hosting.Environment`, set through its own
update action, so the template's rule that `availability_mode` is never caller
input holds (`packages/lagrange_hosting/lib/lagrange/hosting/environment.ex:12-27`). `DeriveAvailability` reads it: production,
paid, chosen gives `:on_demand` with 3600 s; withdrawing it reuses the existing
`start_when_kept_up/1` after-action (`derive_availability.ex:120-133`) that starts
a stopped sandbox. One hour, not the 900 s default: a paid site's visits are
sparser than a preview's and the wake is the cost the owner trades. Price and plan
counting are the owner's decision (tasks.md 1.2).

Alternative: a third availability mode. Rejected: `ash_sandbox`'s template
validates the mode and timeout pair both ways, and every reader would need the new
value; a flag read by the derivation changes one module.

### D4. Capture the snapshot when the sweep stops a sandbox

The sweep is the one moment the platform knows a site is about to sleep and the
app is still up. Before `Lifecycle.stop_sandbox/2`, it fetches `/` through the
sandbox's address with no cookies, follows same-site `href`/`src` links one level
(pages, stylesheets, images, fonts; no scripts), keeps 200 responses that set no
cookie and are not `no-store`/`private`, bounded by `snapshot_max_bytes`
(default 5 MB) and a 10 s total budget. Rows live in `PageSnapshot`, one per
environment and path, replaced as a set. A deployment going live deletes them.

Alternatives: capturing on every deployment (the content is fresh but the app
may change data afterwards, and it costs a capture for apps that never sleep);
capturing at the edge from live traffic (Caddy cache module: a new edge
dependency and it would see personalised responses). Rejected.

### D5. Serve the snapshot from the cold-start plug, then swap to live

`ColdStart` checks the snapshot after the crawler file and before the start
decision: a cookie-less `GET`/`HEAD` for a captured path gets the stored body with
`200`, `Cache-Control: no-store`, `X-Lagrange-Snapshot: <captured_at>`, and, for
HTML, an injected banner ("Saved copy, the live site opens in a moment") and a
small inline script. The script polls `HEAD` of the same path; the plug answers
those with `503` while the sandbox wakes, and once Caddy routes to the app the
first non-503 answer swaps in the live page. A form submit on the snapshot is
intercepted, the button shows "Waking up", and the form is submitted natively when
the probe sees the site. This keeps `sandbox/FR-277/S3` in spirit: no request body
reaches the sandbox through the platform; the stored body was the app's anonymous
public output (Axonn's text of `FR-277/S3` needs the amendment, tasks.md 6.2).

### D6. Hold the request a few seconds before answering

The plug waits up to `hold_ms` (8000 default) for the sandbox to read `:running`,
reading the sandbox record every 250 ms (or the status broadcast of
`Lagrange.Hosting.StatusWatcher` where it reaches the node), then answers
`307` to the same URL so the browser's retry goes to the app through Caddy. A
counter per environment bounds held requests (default 32); over it, answer at
once. Clients that are not browsers (webhooks, API calls, crawlers) get a slow
success instead of a `503`. The hold value is revisited after task 2.1's numbers.

### D7. Measure the wake

`[:lagrange, :hosting, :wake, :ready]` with `duration_ms` from the first request
that found the sandbox not running (the cold-start job's `inserted_at`) to the
application answering its liveness check, plus `environment_id`, `cause`
(`visitor`, `owed`, `boot`) and `waited` (`slot`, `memory`, `none`). The host
status reads p50/p95 over 7 days from the operation log, with the median code of
`Lagrange.Hosting.Publish.Estimate.medians/1` (`publish/estimate.ex:51`) as the
model.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Hosting.Web.ColdStart` | Adopted: the snapshot and the hold are new branches of the existing plug. |
| `Lagrange.Hosting.Routing.CrawlerFile` and its read in the plug (`cold_start.ex:92-116`) | Adopted as the model for `PageSnapshot`: same denormalised tenant, same "stored text served without the sandbox". |
| `IdleSandboxSweepWorker` | Adopted: the capture runs in its stop path. |
| `DeriveAvailability.start_when_kept_up/1` | Adopted for withdrawing the choice. |
| `OperationLog` `duration_ms` (`packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex:511-517`) | Adopted as the store for wake durations. |
| `Publish.Estimate.medians/1` | Adopted as the percentile pattern. |
| `StoreSnapshot` | Rejected: it captures databases before migrations, not HTTP responses. |
| Axonn's site capture (`capture-a-site-as-a-template`, Playwright) | Rejected: a browser per sleep is far heavier than an HTTP fetch, and scripts are not served from a snapshot. |
| Caddy's cache handler | Rejected: a new edge module and it would cache personalised answers (D4). |
| `lagrange_storage` object storage | Rejected for now: 5 MB per environment fits Postgres; switch if the bound grows past it. |

### Enforcement

The derivation rule is enforced by `DeriveAvailability` on every create and
update, and the template's refusal of a caller-supplied `availability_mode`.
The snapshot's privacy rule is enforced in the capture (no cookies sent, responses
setting cookies dropped) and in the plug (a request with a cookie never gets a
snapshot). Graded by the scenarios in `proposed/contract.yaml`.

## Risks / Trade-offs

- [A snapshot shows stale prices or stock] → the banner says it is a saved copy;
  every deployment discards it; it is replaced at every sleep.
- [A snapshot page leaks a page meant for signed-in users] → captured with no
  credentials, so it holds only what any anonymous visitor would get.
- [Held requests pile up during a slow wake] → bounded per environment; the
  answer after the hold is today's page.
- [The capture keeps a sandbox up] → 10 s budget; failure never blocks the stop.
- [An evicted app's webhooks and scheduled jobs stop with it] → only after an
  hour with no request and only when a start needs the room; the operator
  switch keeps production up; the hold answers fast wakes.
- [Eviction depends on the request-activity scrape] → with no scrape within
  twice its interval nothing is evicted, and starts wait as before.

## Migration Plan

One migration adds `hosting_beam_gateways.evict_production` (nullable; nil
follows the config default). Production eviction is on as soon as it ships;
`LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE=false` turns it off without a
migration, and rollback leaves the column unread. The follow-up adds the
`page_snapshots` table. `hold_ms: 0` and `snapshot_max_bytes: 0` switch the new
plug behaviour off without a release.

## Forward review

### Related changes

`mix gatehouse.openspec.related "idle sandbox always running availability cold start sleep"`
returns no open change on the topic: `deployment/FR-017` (memory pressure) and
`sandbox/FR-313` (start gate) are specs this builds on; `notice-a-loop-host-idle-behind-asks`
and `reap-a-cancelled-runs-process-group` are loop-host work and do not apply.

### Options

One-way door: stored data (a new column and table) and the public promise of what
a paid plan keeps running.

Criteria, in order: what the paying user experiences, memory freed, cost to build.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Default sleep for all (D1) | flag flip in `DeriveAvailability` | wakes on every quiet paid app | breaks the paid promise, stops background work | ~20 |
| B. Sleep under memory pressure (D2) | eviction in the start path | evictions at peak | invisible, unfair to the evicted | ~300 |
| C. Opt-in sleep + snapshot + hold (D3-D7), reusing `ColdStart` and `CrawlerFile` | a flag, a resource, plug branches | snapshot rows grow with sleeping apps, bounded per app | stale snapshot content | ~700 |
| Choice | C | | | |

Switch if: under C fewer than a quarter of the warm paid apps opt in within a
month and starts still wait for memory; then build B on top.

### Load and time budget

Capture: up to 10 s and 5 MB per stop, on the sweep's queue, a few times an hour
per host. Snapshot serve: one indexed read by `(environment_id, path)` per request
to a sleeping host, as the crawler file read is today. Hold: one idle process per
held request, at most 32 per environment.

### Complexity

O(paths) per capture, bounded by the byte cap; O(1) per served request.

### Resource bounds

Held connections: bounded per environment. Snapshot storage: 5 MB times sleeping
environments (12 apps: 60 MB). A crash during capture leaves the previous
snapshot set, since the new set replaces it in one transaction.

### Recursion and re-entry

The capture's own requests go to the sandbox's address, not the public hostname,
so they neither wake it nor reset `last_request_at`. The swap script's `HEAD`
probes do hit the public hostname; they are what the visitor's tab does, and they
count as activity once the site is live, which is correct.

### Failure and degraded mode

No snapshot, or a capture failure: today's waiting page. Status broadcast missed:
the hold times out and answers as today.

### Security and tenancy

The snapshot is keyed by environment and read by hostname resolution as the
crawler file is; tenant isolation follows `CrawlerFile`'s policies. Only
anonymous responses are stored. The injected script is inline and same-origin,
and only on snapshot pages.

### Public interface

New: `Gateway.evict_production` and its action, the production tier of `Beam.Eviction`; follow-up `PageSnapshot`; the wake
telemetry event; `hold_ms` and `snapshot_max_bytes` under
`Lagrange.Hosting.Web.ColdStart`. Unchanged: every existing answer of the plug
for a request the snapshot does not cover.

### Observability

The wake event and the host status p50/p95 line; counts of snapshot serves and
hold timeouts as metadata on the wake event. Alarm: p95 over 30 s for a day.

### Second and third step

With wake numbers in hand: pick the hold value, decide on prewarming on hover or a
faster start; with opt-in uptake known: price it, or build D2.

### Grounding

Every path:line above was read on `main` at `016a3c9a7` (Lagrange) and the Axonn
checkout of 2026-11-19.

## Open Questions

- The default per-environment hold bound (32) and the 5 MB snapshot cap are
  guesses to revisit with task 2.1's numbers; neither changes the specs.
