## Why

On 2026-11-19 the owner set the dependency policy: dependencies are raised
to patched versions on advisories and refreshed automatically on a
schedule, through the normal gates (standing permission 15). Two approved
drafts carry most of it, neither on `main` yet:

- `catch-dependency-drift-on-main-each-night` (lane `test-impact`) opens a
  lane each night for every unaccepted advisory, retired package and
  breaking release of a direct dependency (`testing/FR-1385`,
  `coding-loop/FR-567`, `deployment/FR-431`). Its Non-Goals leave out
  "minor and patch releases inside the requirement with no advisory", so
  they "stay with `mix deps.update` when someone wants them".
- `refresh-dependencies-on-each-advisory-from-a-warm-registry` (lane
  `reliability-drafts`) starts that refresh within one tick of a base
  finding and keeps a warm Hex cache (`coding-loop/FR-577`,
  `deployment/FR-432`).

On `main` the only dependency check is the audit of `testing/FR-297`
(`packages/gatehouse/lib/gatehouse/deps_audit.ex:37`), which reads
advisories and retirements, not how far a lock lags. So nothing moves a
lock that has no advisory. A lock that sits for weeks
gathers many small moves, and when an advisory finally comes the bump that
clears it also has to carry all of them at once. That is the bump most
likely to go red.

## What Changes

- **One refresh lane per repository each week (`coding-loop/FR-604`).** On
  the weekday `deps: [refresh_weekday:]` names (default Monday), the
  nightly `mix lagrange.loop deps_drift` of `coding-loop/FR-567` also runs
  `mix deps.update --all` with each tracked lock's writer
  (`testing/FR-938`), which moves every dependency within its requirement
  and never edits `mix.exs`. If no lock changed, it records a
  `deps_refresh` event with `unchanged` and opens nothing. Otherwise it
  opens one lane `lane/deps-refresh-<ISO week>` from the base tip, commits
  the locks, and runs the lane's precommit and prepush. A green lane is
  pushed for landing. A red one is pushed too, and one inbox item keyed
  `deps:refresh:<ISO week>` names the failing step and its log.
  `deps: [refresh_weekday: nil]` turns the refresh off for a repository.

## Non-Goals

- Advisories, retired packages and breaking releases, and their lanes:
  `catch-dependency-drift-on-main-each-night`.
- Starting a refresh on a finding, and the Hex cache:
  `refresh-dependencies-on-each-advisory-from-a-warm-registry`.
- Landing the lane: it waits for the landing that takes every lane.
- A lane per package. One lane per repository and week keeps the queue to
  one entry, as the drift draft's concern about flooding asks.
- Products' own `deps.accepted` rows; they stay theirs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-604` (added).

## Metric

- Locked dependencies behind the newest release inside their requirement,
  per repository: counted from `mix hex.outdated --all` by task 2.1 for
  Lagrange, RESHER and ash_sdui as `MEASURED <date>`. Target: none older
  than 7 days after the first refresh lands.
- Refresh lanes that go red, per month: no baseline; reported.

## Impact

- `lagrange_loop`: the `deps_drift` command of `coding-loop/FR-567` gains
  the weekly refresh; `Lagrange.Loop.Config` gains `deps: [refresh_weekday:]`.
- No new timer: the nightly unit of `deployment/FR-431` runs it.
