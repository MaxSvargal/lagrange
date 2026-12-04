## Context

A tenant site's dynamic request reaches hosting today only as a proxy to
a sandbox. Simple projects run no sandbox, so their requests must run in
the platform's BEAM, beside every other tenant's. That is safe only if
the platform bounds each request and hands the product nothing that
reaches across tenants.

Reuse record: the edge reconciler for the route, the environment and
hostname records for `Host` lookup, `Hammer` (already a dependency of
the web kit) for the rate limit, `Lagrange.Engine.Clock`, the per-
extension supervisor of `platform/FR-339`, the environment store and
pool of `give-each-environment-its-own-database`. New: the plug, the
behaviour, the limiter, the handles, the suite.

## Decisions

### D1 A plug and a behaviour, not a router contribution

The seam is one plug mounted by hosting at `/_site/`; the product
configures `site_handler:` on its hosting extension. Alternative: the
product contributes routes through `Lagrange.Extension.routes/0`
(rejected: the checks would run only if each product remembered to
call them).

### D2 A process per request under a per-tenant limiter

The plug starts a `Task` under the handler extension's supervisor with
`max_heap_size: %{size: 1_000_000, kill: true}` and awaits it for 2 s.
A per-tenant counter (ETS, `update_counter`) admits 8; a ninth waits on
a queue up to 1 s. Alternative: a pool per tenant (rejected: hundreds
of idle pools; the counter costs one ETS row per active tenant).

### D3 Idempotency in the environment's database

A `site_idempotency` table in the environment store keeps the key, the
status and the body of a finished answer for 24 hours. A repeat while
the first is running waits for it. Alternative: ETS (rejected: lost on
restart, and two nodes would both run the post).

### D4 Handles as a struct of closures over one environment

`Handles` holds `repo` (a dynamic repo pinned to the environment's
pool), `insert_job/1`, `presign/2` (prefix fixed), `now/0`. The struct
has no environment id field the handler could change. The suite's
isolation case builds handles for tenant A and asserts tenant B's rows
and objects are unreachable through each.

### D5 Versions

`SiteHandler.version/0` returns an integer. The seam serves versions
`current` and `current - 1`; a handler on an older one fails the boot
check naming both. The suite takes `version:` and runs both during a
window.

## Risks

- A handler that blocks in a NIF ignores the timeout's kill until it
  returns. The suite fails a handler that holds a request past 2 s.
- The rate limit per tenant can starve a popular site; the numbers are
  config.

## Open questions

1. **What does a visitor see when a site is over its limit?** Options:
   (a) a bare 429 with `Retry-After`; (b) the site's own "busy" page if
   it has one, else a platform page, with status 429. Recommendation:
   (b). A visitor gets a page that says what happened, and the status
   stays right for clients.
