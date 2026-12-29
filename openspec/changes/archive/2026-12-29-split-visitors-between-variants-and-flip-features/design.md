## Context

See proposal.md, "Why". Today a product's variant choice is a deployment
setting read through `Lagrange.Config` (Axonn's `marketing_home`,
`landing_catalog_preview`). The web kit registers plugs on a product's
endpoint through `Lagrange.Extension.endpoint_plugs/0` and settings through
`config_keys/0`. The observability package already aggregates
`Telemetry.Metrics` counters per minute into `Lagrange.Observability.Rollup`
rows keyed by a `tags` map, and `Lagrange.Observability.series/4` reads
them back; the admin kit draws pages over those series. The engine's agent
experiments bucket projects with `:erlang.phash2/2`
(`Lagrange.Engine.Evals.Experiments`).

## Goals / Non-Goals

**Goals:** one declaration per experiment or flag; server-side assignment
that is sticky, deterministic and overridable from the URL; counts a
person can read as a result; nothing a product must store.

**Non-Goals:** beyond the proposal's: no LiveView session helper (a
LiveView reads the variant its dead render chose through the product's
own `live_session` session map; added when a consumer needs it), no
per-request override for operators only.

## Decisions

### D1. Declarations are modules, collected from config

`use LagrangeWeb.Experiments.Declaration, key: :front_door, version: 1,
variants: [landing: 5000, classic: 5000], control: :landing, goals:
[:brief, :signed_up]` compiles the declaration into callbacks; `flag:
true, rollout: 2000` declares a flag (variants `off: 8000, on: 2000`).
The product lists its modules under `config :lagrange_web_kit,
LagrangeWeb.Experiments, declarations: [...]`, read in
`LagrangeWeb.Experiments.Config` only. A boot check
(`Lagrange.Extension.boot_checks/0`) runs the FR-1950 validation, so a bad
declaration stops the boot rather than mis-splitting traffic.

Alternatives: rules as data in a table edited in the console (FunWithFlags
style) — rejected by Principle XIII (a package takes behaviour as modules,
never rules held as data) and because a split edited at run time cannot be
reviewed or rolled back with the code. A single map in config — rejected:
a module carries goals and docs and is greppable from its call sites.

### D2. Assignment order and the forced mark

`LagrangeWeb.Experiments.Plug` (registered by `LagrangeWeb.Extension`)
decodes the cookie and the `ab_`/`ff_` query parameters into the conn's
private map and registers one `before_send` callback; it resolves no key
by itself, so a browser enrols only where a page asks. `variant(conn, key)
:: {conn, variant}` resolves in the order of FR-1951 and enrols;
`enabled?(conn, key) :: {conn, boolean}` is the same for a flag;
`peek(conn, key) :: variant | nil` reads without enrolling and changes
nothing; `goal(conn, key, goal) :: conn` reports a goal;
`assignments(conn)` lists what the request resolved, also as
`conn.assigns.lagrange_experiments`, for a product's layout or analytics.
The `before_send` callback writes the cookie and the cache headers once.
Returning the conn rather than hiding state in the process dictionary
keeps the plug pure and testable with `Plug.Test`.

Query names `ab_<key>` and `ff_<key>` are fixed, not configurable: a QA
link reads the same on every product. A query variant is stored with
`forced: true` so a person who opened a QA link keeps seeing it while
navigating, and is never counted (FR-047). Conclusion comes from
`LAGRANGE_EXPERIMENTS`, parsed once at boot into the config module.

Crawlers: a user agent matching `~r/bot|crawl|spider|slurp|
mediapartners|facebookexternalhit|vkshare|yandex|bingpreview|
lighthouse|headless/i` gets the control, forced, without a cookie. This
follows the search engines' guidance for tests on one URL: crawlers see the
canonical page, not a random arm, and are not counted.

### D3. The bucket

`bucket = :erlang.phash2({key, version, visitor_id}, 10_000)`, then the
variant whose cumulative weight range holds it, in declaration order. This
is the engine's function shape, stable across nodes and OTP releases, and
uniform enough for FR-1952/S2. The visitor id is 16 random bytes,
url-safe Base64, made on the first enrolment.

Alternative: SHA-256 or Murmur3 (GrowthBook, Optimizely) — equivalent
uniformity at 10 000 buckets; `phash2` avoids a second hashing convention
in the platform.

### D4. One signed cookie

Name `_lg_xp`, value `Plug.Crypto`-signed term
`%{v: visitor_id, a: %{key => {variant, version, forced?, goals}}}` via
`put_resp_cookie(..., sign: true)` with the endpoint's `secret_key_base`;
HttpOnly, SameSite=Lax, `secure: conn.scheme == :https`, max-age 180 days.
Signed, not encrypted: it holds nothing secret, and signing stops a hand
edit from enrolling a browser in an arm without the forced mark. Goals
already counted ride in the entry so a goal counts once per browser
(FR-047) without server state. Size: about 40 bytes per entry; at the
cap of 20 declarations the cookie stays under 1 KB.

A response that resolved any key gets `cache-control: private` (unless
already `no-store`) and `vary: cookie`, so a shared cache never serves one
browser's arm to another.

### D5. Counts through the rollups

The plug emits `[:lagrange, :experiment, :enrolled]` with metadata
`%{experiment: key, variant: v}` when an unforced assignment is first
stored, and `goal/3` emits `[:lagrange, :experiment, :goal]` with `goal`
added, once per browser and goal, for declared goals and unforced
assignments only. `Lagrange.Observability.Catalog` gets one entry kind,
`:experiment`, read from the web kit's config at catalog build time
through `Lagrange.Config` (observability reads the declaration list as
data, it does not call the web kit), and `Metrics` derives
`lagrange.experiment.enrolled.count` and `lagrange.experiment.goal.count`
tagged `experiment`, `variant`, `goal`. Tags are bounded by the
declarations, so the rollup's cardinality rule holds. No new table: the
rollups are already pruned and read by `series/4`.

Alternative: a counts table in the web kit — rejected, it would duplicate
the rollup's upsert, pruning and per-minute reads.

### D6. The results page

`LagrangeAdminWeb.WebExperimentLive` at `/experiments/web` lists the
declarations with any conclusion, and for one experiment sums the two
counters over the chosen period per variant. Statistics are a pure module,
`LagrangeAdminWeb.WebExperimentLive.Stats`: Wilson interval (z 1.96),
pooled two-proportion z-test with a two-sided p from `:math.erfc/1`, and
the chi-square goodness-of-fit for the sample ratio, its p from the
chi-square survival function for k−1 degrees of freedom (`erfc` for one
degree; the regularized gamma series for more). The page states the test
is fixed-horizon so a reader does not stop at the first p under 0.05.

## Reuse record

| Candidate | Use |
|---|---|
| `Plug.Conn.put_resp_cookie/4` with `sign: true` | adopted: the cookie codec |
| `:erlang.phash2/2`, as in `Lagrange.Engine.Evals.Experiments` | adopted: the bucket |
| `Lagrange.Extension.endpoint_plugs/0`, `config_keys/0`, `boot_checks/0` | adopted: registration, setting, validation |
| `Lagrange.Config` | adopted: the only reader of Application env |
| `Lagrange.Observability.RollupReporter`, `Rollup`, `series/4` | adopted: counts and reads |
| `lagrange_admin_kit` page shell and `Lagrange.Observability.series/4` readers (`PerformanceLive`) | adopted: the results page |
| `Lagrange.Engine.Evals.Experiment*` (agent experiments) | not adopted: arms are pipeline configurations of projects, stored and started by operators; sharing would couple the web front to the engine |
| `fun_with_flags` (hex) | not adopted: flags as data in Redis or Ecto, no weighted variants, a new dependency |
| `ua_inspector` / `browser` (hex) | not adopted: a full UA database for one crawler test; a regex does it |
| `Lagrange.Observability.FunnelEvent` (FR-008) | not adopted: it records per action commit in a tenant transaction; enrolment is per browser and has no tenant |

## Risks / Trade-offs

- [A QA link shared publicly pins strangers to an arm] → they are forced
  and never counted; the empty parameter clears it; the share of forced
  traffic is visible as the gap between page views and enrolments.
- [Cookie-clearing browsers enrol twice] → counted as two browsers, the
  usual bias of cookie-based tests; noted on the page.
- [Peeking at p-values inflates false positives] → the page says the test
  is fixed-horizon; sequential testing is a non-goal.
- [A variant renders slower and skews conversion] → products compare
  arms' latency in the existing route metrics; not in this change.
- [The crawler regex misses a bot] → the bot is enrolled and counted like a
  browser; enrolment SRM catches a large skew.

## Forward review

### Related changes

`mix gatehouse.openspec.related "experiment variant cookie feature flag
split traffic"` (2026-12-09): `admin-console/FR-030` (agent experiments)
is a different subject, kept apart (reuse record); `accounts/FR-019` is a
single deployment flag, unaffected. No open change covers web traffic
splitting. Axonn's `test-two-front-doors-each-with-its-studio` depends on
this one.

### Options

One-way door: the cookie's name and format and the query parameter names
are a public interface; links with `ab_`/`ff_` get shared and cookies live
180 days.

Criteria, in order: the person's page never fails over the mechanism;
results are trustworthy; the least code and state.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Declarations in code, signed cookie, rollup counts (chosen) | one plug, one LiveView | 200 declarations: cookie grows, cap at 20 per product | low | ~700 |
| B. Rules as data, assignments stored per visitor in Postgres | table, console editor, a read per request | a row per visitor per experiment; a query on the hot path | runtime edits nobody reviewed | ~1 500 |
| C. Extend the engine's `Evals.Experiment` resources | reuse of arms and figures | web traffic in an engine table | couples web front and engine | ~900 |

Choice: A.

Switch if: a product needs more than 20 live declarations, or needs to
change a split without a deploy more than once a week.

### Load and time budget

Per request that reads a key: one cookie verify (HMAC over under 1 KB,
measured class of cost ~5 µs), one `phash2` (~1 µs) per key, one cookie
sign when changed. Requests that read no key pay one `assigns` put and a
`before_send` that returns early. No database call.

### Complexity

O(k) per request in the declarations read, k ≤ 20; the results page is
O(v × g × minutes) over rollup rows, v variants, g goals.

### Resource bounds

No process, table or connection is started. Telemetry events go to the
existing reporter, whose ETS table gains at most declarations × variants ×
(1 + goals) keys per minute.

### Recursion and re-entry

`before_send` runs once per response; a halted conn that re-enters the
plug (a product forwarding to another router) reuses the private state
already set rather than resolving twice.

### Failure and degraded mode

A bad cookie, an unknown query value or an unknown conclusion falls back
to the next source and logs; a page is never refused. If telemetry
handlers detach, counts stop and pages still render; the results page
shows the last minute with data.

### Security and tenancy

The cookie holds a random id and variant names, no personal data, and is
signed with the endpoint secret. No tenant id is read or written; the
admin page is operator-only through the admin kit's existing guard. A
flag is not an access control (proposal, Non-Goals).

### Public interface

New: the declaration macro, `variant/2`, `peek/2`, `enabled?/2`,
`goal/3`, `assignments/1`, the `LAGRANGE_EXPERIMENTS` setting, the `_lg_xp`
cookie and the `ab_`/`ff_` parameters, the two counters. Nothing existing
changes.

### Observability

The two counters per variant; the results page; a boot warning per ignored
conclusion pair. The alarm is the page's sample-ratio warning.

### Second and third step

A LiveView session helper when a LiveView needs a variant on reconnect;
sequential testing on the page; targeting by signed-in attributes if a
product asks. At 10x declarations the cookie cap forces old experiments to
be concluded and deleted, which is the hygiene wanted.

### Grounding

`packages/lagrange_resource/lib/lagrange/extension.ex` (callbacks),
`packages/lagrange_observability/lib/lagrange/observability/rollup.ex`
(tags), `packages/lagrange_engine/lib/lagrange/engine/evals/experiments.ex:71`
(`phash2` buckets), and the Axonn repository's runtime config, where
`AXONN_MARKETING_LANDING` sets `marketing_home`.
