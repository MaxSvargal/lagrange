## Context

The request seam (`routing/FR-064` to `FR-066`) gives a product one
handler per site. Actions, hooks and events are smaller contributions
that several packages can make (an integration package brings its
action; a payments package its hook), so each is its own point.

Reuse record: the seam's checks and handles, the kernel's connections
and exchange log, Oban for retries, `platform/FR-339`'s supervisor per
extension, the seam's version rule (D5 of the seam). New: three
behaviours, their dispatchers and suites.

## Decisions

### D1 Contributions are listed by the extension

`Lagrange.Extension` gains no callback. A hosting extension lists its
contributions in config, `site_actions:`, `site_hooks:`, `site_events:`,
read at boot and checked for `version/0`. Alternative: new
`Lagrange.Extension` callbacks (rejected: every extension would gain
three empty callbacks; only site products use them).

### D2 Actions run in the caller's bounded process

`Actions.run/3` runs inside the request's process, so `routing/FR-065`'s
heap and time limits hold. The connection is loaded by the project's
organization; the action sees decrypted secrets only through the
kernel's `Context`, which redacts them in the log.

### D3 Hooks verify first

The dispatcher calls `verify(conn, handles)`; only `{:ok, event}` leads
to `handle(event, handles)`. The suite includes a case that sends a
forged body and asserts `handle/2` is not called.

### D4 Events through Oban in the environment store

The dispatcher inserts one job per sink in the environment store's
`oban_jobs`, so an exported application drains the same rows with its
own Oban. Until the drainer of `keep-the-core-compact` 4.8 lands, a
platform worker per active environment runs them. Outcomes go to
`site_event_outcomes`.

### D5 Supervision

Each contribution's processes (a hook's verifier pool, a sink's
workers) start under the contributing extension's supervisor. The
points' test kills one sink's tree five times in a second under load and
asserts the other sinks keep delivering.

## Risks

- A sink slow to deliver fills its queue; Oban's per-queue limits bound
  it.

## Open questions

None.
