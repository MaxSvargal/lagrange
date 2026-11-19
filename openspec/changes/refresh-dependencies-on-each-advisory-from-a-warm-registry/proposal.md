## Why

On 2026-11-19 the advisory for `idna` turned every Lagrange prepush red
before anyone had bumped `main`, and the RESHER and Axonn locks drifted
apart from Lagrange's. The same day the owner set the policy: dependencies
named by specs are downloaded without asking and updated automatically,
on a schedule per repository and on any audit finding.

`catch-dependency-drift-on-main-each-night` (branch `lane/test-impact`,
not on main) drafts a nightly report and a bump lane per candidate, on a
timer per repository marked prepush. Two parts of the policy are not in
it:

- A finding waits for the night. An advisory published at 09:00 blocks
  work until 02:00 the next day unless someone bumps by hand.
- The host resolves dependencies online. `repo.yml` runs `mix deps.get`
  against hex.pm at setup
  (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:220`),
  and a lane gate runs `mix deps.get` before its precommit
  (`roles/loop_host/files/lagrange-lane-gate`). When hex.pm is slow or
  down, every seat waits or fails at the fetch.

## What Changes

- **A finding starts the refresh at once (`coding-loop/FR-577`).** The
  watch starts the dependency refresh for a repository within one tick of
  a `deps_base_finding` event or a red `deps.audit` on the base, besides
  its schedule, once per package and advisory. Every repository the watch
  serves is refreshed on its schedule, products included, with no ask;
  a green refresh lane goes to landing like any lane, and a red one opens
  one inbox item.
- **The host keeps a warm Hex cache (`deployment/FR-432`).** The
  `loop_host` role installs a shared `HEX_HOME` cache per host, filled by
  a timer that fetches the registry and every package in the tracked
  locks of each served repository (default every 6 hours) and after each
  refresh lands. `mix deps.get` on the host runs with that cache, and when
  hex.pm does not answer within 30 seconds it is retried offline
  (`HEX_OFFLINE=1`) from the cache; the event names the fallback.

## Non-Goals

- The bump lane itself and its report: `catch-dependency-drift-on-main-each-night`.
- Not failing a lane on a base finding: `report-a-base-advisory-as-a-base-finding`.
- A private Hex mirror or repository; the cache is Hex's own, on disk.
- Packages no spec or lock names.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-577` (added).
- `deployment`: `deployment/FR-432` (added).

## Metric

- Hours from an advisory's first base finding to the refresh lane's
  start: up to about 17 hours under a nightly timer alone; target under
  one tick.
- Host `mix deps.get` runs that fail on the network, per day: no
  baseline; task 3.1 counts them as `MEASURED <date>`. Target 0 while the
  cache holds the locked versions.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (the trigger), the refresh
  command of `catch-dependency-drift-on-main-each-night` when it lands.
- `lagrange_host`: the `loop_host` role (a cache directory, its timer and
  service, `HEX_HOME` in the account environment, the offline retry in
  `lagrange-lane-gate` and `repo.yml`).
