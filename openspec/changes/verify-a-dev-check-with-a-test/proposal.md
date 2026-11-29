## Why

On 2026-11-29 Axonn's loop on 217 parked
`publish-managed-sites-without-a-coder` task 5.1 ("verify on the dev
server") with the ask "no dev Postgres on 5434, no .env". The sites
chain, Axonn's first priority, stopped behind a check a test can make:
the loop host has the test database, the fakes for model calls and
LiveView and ConnCase tests that drive the same router, endpoint and
pipelines the dev server serves.

The coder's prompt names "a machine is missing" as a blocker
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:19`), and the
approved `tell-the-coder-what-is-not-a-blocker` (`coding-loop/FR-777`
to `coding-loop/FR-780`) keeps `missing_machine` as a kind that asks a
person. A dev server, a dev database, an `.env` and a browser session
fit that kind as written, so every task that says "verify on the dev
server" or "check in the browser" still becomes an ask.

The operator, 2026-11-29 (translated): "Everything must run in the test
environment, and if an agent needs to check something there, it can
write a test that reproduces the application's work exactly as in the
dev environment. Things like this must not stop the work!"

## What Changes

- **`coding-loop/FR-1551`: a dev check is a test.** The coder's system
  prompt and the loop branch of `lagrange-lane-protocol` say that a
  task asking to verify on a dev server, against a dev database, with
  an `.env` or in a browser is done by a test that drives the same path
  the dev server would (a LiveView or ConnCase test with fakes for
  model calls; a browser journey only for a core flow), that the task
  records the test and its result, and that none of these is
  `missing_machine`.
- The runner's not-a-blocker check (`coding-loop/FR-780`) gains one
  rule: a `missing_machine` or `needs_person` note whose evidence names
  a dev server, a dev database, an `.env`, a dev port or a browser
  session goes back once with the rule of FR-1551 instead of parking.

## Non-Goals

- Production checks and deploys: they stay person items.
- Real model calls in tests: `mix test.live` on request only, unchanged.
- The kinds, schema and routes of `coding-loop/FR-777` to `FR-780`:
  unchanged; this change adds one sentence and one check.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1551` (added).

## Consumers

- Axonn, Reelsberry and Lagrange loops on 217: every coder session reads
  the system prompt; every lane reads `lagrange-lane-protocol`.
  Cost: one sentence in the prompt, one check before the route.
  Escape hatch: a task that needs production still parks.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Asks parked for a missing dev server, dev database, `.env` or browser | 1 on 2026-11-29 (Axonn 5.1) | 0 |
