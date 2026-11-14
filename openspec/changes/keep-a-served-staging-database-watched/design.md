## Context

`lagrange-serve ROW DIR` (`deployment/FR-346`) installs a release, runs the
row's migrate, swaps `current`, restarts and probes `answers()`: a curl to
`http://127.0.0.1:PORT/` that is green on any code below 500. Caddy puts basic
auth in front (`deployment/FR-345`), so a visitor never reaches the app
without credentials; the probe goes to the port directly, but `/` of a
Phoenix app can answer 302 or 200 without a query. Each run of the script is a
verdict row (`deployment/FR-359`). The `serve_row.yml` tasks start an
installed row's unit but never migrate: only a reinstall does. The
alerting role watches `PHX_HOST/health` of the platform and units, not serve
rows.

Evidence, host dev1, row resher, 2026-11-13 to 2026-11-14: a converge dropped
and recreated the cluster (the backups role was not on the host). `resher-serve`
ran on its release with an empty database for about 24 hours. Repair:
`sudo lagrange-serve resher /opt/resher/current`, whose migrate restored the
tables.

## Goals / Non-Goals

Goals: a database failure under a served row is red within minutes; a converge
leaves a served row either healthy or failing loudly.

Non-goals: restoring data (backups are `deployment/FR-044` territory); a
self-healing watch that migrates on its own (D5); checking the platform's own
slots; a health protocol beyond 200.

## Decisions

D1. `serve.health_path`, default `/healthz`, a path starting with `/`, read
into `serve.conf` as `SERVE_HEALTH_PATH`. `answers()` asks it on
`127.0.0.1:PORT` (not through Caddy, so no credentials) and is green only on
200. The contract for a served product: the handler answers non-200 when the
database is unreachable or any migration of the release is not applied. A bare
`select 1` is not enough: RESHER's `/healthz` answered 200 on the empty database
of 2026-11-13 (measured by the orchestrator on 2026-11-14 before the repair).
The platform does not trust the handler alone: a row may set `serve.pending`, an
expression that returns the count of pending migrations (RESHER:
`Resher.Release.pending_migrations()`), and `--check` evaluates it in the release
as the row's account with the owner role; a count above 0, or an expression that
fails, is red (`red pending N`). A row without `pending` relies on the handler.

D2. Modes of `lagrange-serve`: `ROW DIR` installs as today; `ROW --check`
probes once and prints `green` or `red CODE`, exit 0 or 1, no verdict row of its
own, and also runs `serve.pending` when set; `ROW --migrate` runs the migrate expression of the current release as the
row's account with the owner role (the same `systemd-run` as the install), then
restarts the unit, and ends as gate `serve-migrate` in the verdict stream. The
sudoers entry for the loop owner is unchanged (install only); `--check` and
`--migrate` are for root.

D3. Converge: after "An installed release runs", a task runs `--check` when
`current` exists; a red answer runs `--migrate`, then `--check` again with
the 60 s window of the install; red again fails the play with the row name.
Alternative considered: migrate on every converge, since migrations are
idempotent. Rejected: a healthy host converge must change nothing
(`deployment/FR-345/S2`), and a migrate on every converge is a lock on a live
database for no signal. The probe is the test.

D4. Watch: a `lagrange-serve-watch.timer` (every 2 minutes, root, one oneshot
unit) runs `--check` for each row listed in `/etc/lagrange/serve/*/serve.conf`
and records `green` or `red` in `/var/lib/lagrange/serve/ROW.health` (world
readable). It writes a `serve-health` verdict row only on a change (green to
red, red to green), commit `current`'s release name, so a long outage is one red
row and one green row, not 720. A `flock` shared with install and migrate
keeps the watch silent during them.

D5. The watch only reports. Migrating on its own would turn a wrong
migration or a dropped database the owner wants to look at into a silent
repair; the repair is the converge's (D3) or a person's `--migrate`. The red
row names the repair command.

D6. Alert: `product-alert` reads the `.health` files named by
`LAGRANGE_ALERT_SERVE_ROWS` (written by the alerting role from the loop
rows) and observes `serve-health:ROW` critical, `hold=2` (two consecutive
minutes), with the repair command as the hint. Together with D4: at most 2 +
2 minutes from break to alert.

D7. `LoopRows.check/1` refuses a `health_path` that is not a string of
`/` followed by URL path characters, and a `pending` that is not a non-empty
string, naming the row.

## Edge cases

- Row without a release (`current` absent): no check, no verdict.
- Probe window: a restarting unit is red for seconds; the watch needs two
  reds in a row (`.health` stays green after the first red) before it writes.
- Product with no handler: red by D1; the message says the path asked.

## Reuse record

- `lagrange-verdict` (`deployment/FR-359`): rows for `serve-migrate`,
  `serve-health`.
- The `answers()` loop and `systemd-run` migrate of `lagrange-serve`: moved
  into functions the new modes share.
- The alerting role's `observe`/`hold` and send (`deployment/FR-044`).
- `usage-rules/hosts.md` section on serving a row.

## Risks / Trade-offs

- [A probe that touches the database every 2 minutes] -> one `SELECT 1`
  per row; negligible next to the app.
- [A product without `/healthz` goes red] -> stated in the proposal; the
  `health_path` line is the escape.
- [A migrate on a damaged database fails] -> the converge fails with the
  row name and the verdict row holds the log path.

## Migration Plan

Land with the role; converge the host: rows whose handler meets the D1
contract stay green; the RESHER row first gets its pending-migration check
(see Open questions). Rollback: set `health_path: "/"`
on the row and revert the role.

## Open questions

None for this tree. The RESHER row's consumer work is a RESHER change, named in
the proposal and not written here: `/healthz` also fails on pending migrations,
and a release function `Resher.Release.pending_migrations/0` returns the count
that the row's `serve.pending` evaluates.
