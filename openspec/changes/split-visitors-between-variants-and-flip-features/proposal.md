## Why

A product on Lagrange cannot show two versions of a page to two groups of
visitors and learn which one works better. Axonn has two front doors (the
bundled marketing landing and the original composer front door) and picks
one with a deployment setting, `AXONN_MARKETING_LANDING`, so every visitor
sees the same one and nothing is measured. Settings like
`landing_catalog_preview` are on/off per deployment and need a restart to
change. The web kit's endpoint plugs
(`packages/lagrange_web_kit/lib/lagrange_web/router.ex:171`) carry
nothing that assigns a request to a variant. The owner asked for A/B/n tests and feature flags on the platform
(2026-12-09): variants chosen by a URL query parameter, kept in a cookie,
with assignment and rotation done the standard way.

## What Changes

- **Declared experiments and flags.** A product declares each experiment
  or flag as a module in `LagrangeWeb.Experiments`: a key, a version,
  weighted variants (two or more: A/B/n), a control variant and its goals.
  A flag is the same declaration with two variants, `off` and `on`, and a
  rollout share. Declarations are checked at boot.
- **Assignment.** One plug, registered through the web kit's extension,
  makes the assignments readable on every browser request. A variant comes
  from, in order: the URL query override (`?ab_<key>=<variant>`,
  `?ff_<key>=on|off`), the deployment's conclusion of the experiment, the
  browser's sticky cookie, and a deterministic weighted bucket from a
  random visitor id. Crawlers get the control and no cookie. A forced
  assignment (query or conclusion) is marked and never counted.
- **The cookie.** One signed first-party cookie holds a random visitor id
  and the browser's assignments: no personal data, HttpOnly, SameSite=Lax,
  Secure on HTTPS, 180 days. A response that read an assignment is private
  and varies by cookie.
- **Rotation and ramp.** Changing weights moves only browsers not yet
  enrolled; bumping an experiment's version reshuffles everyone; a
  concluded experiment gives every browser the chosen variant; removing a
  declaration drops its entry from the cookie.
- **Counts.** Enrolment and each goal are counted once per browser, per
  experiment and variant, through the observability rollups. No new table.
- **Results page.** The admin console gets a page per experiment: enrolled
  browsers, goal rate with a 95% interval, lift against the control, a
  p-value, and a sample-ratio-mismatch warning.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: declarations, assignment order, deterministic bucketing,
  the assignment cookie and its cache headers, and feature flags.
- `observability`: enrolment and goal counts per experiment and variant.
- `admin-console`: the experiment results page.

## Non-Goals

- No targeting rules (country, plan, tenant, user attributes) and no rules
  held as data or edited at run time in the console. A rule is a
  declaration in code; the run-time levers are the query override and the
  deployment's conclusion.
- No multi-armed bandit or automatic winner. Weights change by a code
  change; a winner is chosen by a person.
- No sequential testing, CUPED or Bayesian analysis. The page shows a fixed
  two-proportion test and says so.
- No client-side assignment and no JavaScript SDK. Assignment is
  server-side; a page that needs the variant in JavaScript reads it from
  markup the product renders.
- No third-party analytics wiring (Metrika and the like). A product sends
  the variant there itself.
- No tenant-scoped experiments inside generated applications. This is the
  products' own front ends.
- No access control. A flag is a release toggle: anyone can force it with
  the query parameter, so code a person must not reach stays behind
  policies, not behind a flag.
- The engine's agent experiments (`admin-console/FR-030`) are untouched and
  share no code with this.

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/experiments/`: the
  declaration behaviour, the plug, bucketing, the cookie codec, the
  reading API (`variant/2`, `peek/2`, `enabled?/2`, `goal/3`) and the
  config module; `LagrangeWeb.Extension` registers the plug and the
  `LAGRANGE_EXPERIMENTS` setting.
- `packages/lagrange_observability`: the catalog derives two counters per
  declared experiment.
- `packages/lagrange_admin_kit`: one LiveView under `/experiments/web`.
- `api.snapshot` of the three packages, the web kit's `options.ceiling`.
- No migration.

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/plugs/front_door.ex` picks the
  front door from the `front_door` experiment instead of the
  `marketing_home` setting, and
  `apps/axonn_web/lib/axonn_web/controllers/marketing_landing_controller.ex`
  reads the `landing_catalog_preview` flag (Axonn change
  `test-two-front-doors-each-with-its-studio`).
- Reelsberry: tests its storefront landing against its catalog-first home
  page with the same declaration and reads its own release toggles as
  flags.

Cost: one behaviour (`LagrangeWeb.Experiments.Declaration`), one plug, five
public functions (`variant/2`, `peek/2`, `enabled?/2`, `goal/3`,
`assignments/1`), one setting (`LAGRANGE_EXPERIMENTS`), two derived
counters and one admin page.
Escape hatch: a product reads `conn.assigns.lagrange_experiments` or the
cookie itself and decides variants in its own plug; the counters are plain
`:telemetry` events a product may emit from any code.

## Metric

`product_experiments_with_a_readable_result`, higher: the number of
declared experiments across Lagrange products whose results page shows at
least one goal count per variant. It is 0 today (no product can split
traffic); this change and Axonn's pilot make it 1.
