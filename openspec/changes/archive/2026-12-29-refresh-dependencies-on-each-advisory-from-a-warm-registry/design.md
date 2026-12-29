## Context

The audit of `testing/FR-297` fails on an advisory; the nightly drift
lane is a branch draft; the host fetches from hex.pm at setup and before
each lane gate. Hex supports `HEX_HOME` for its cache and `HEX_OFFLINE=1`
to resolve from it.

## Goals / Non-Goals

**Goals:** the refresh starts when the finding appears; a seat resolves
dependencies when hex.pm does not answer.

**Non-Goals:** the bump lane's logic; a private registry.

## Decisions

- **D1. Trigger by event.** The watch reads `deps_base_finding` events
  and the base's `deps.audit` verdict each tick and starts the refresh
  for the repository once per package and advisory. *Alternative:* a
  short timer. Rejected: it either waits or polls the feed for nothing.
- **D2. Every served repository, no ask.** The owner's policy of
  2026-11-19 makes the refresh standing for every repository the watch
  serves; the per-repository schedule is the drift timer, with the same
  default.
- **D3. One cache per host.** `HEX_HOME` points at a directory of the
  loop group with mode 2775, created by a tmpfiles rule and owned by the
  loop owner: the fill writes the packages, and every loop account writes
  the registry Hex updates in it. The fill resolves, for each tracked
  lock, a scratch project whose dependencies are exactly the lock's
  hexpm entries at their locked versions, so the checkout's path
  dependencies are not needed (SCR-002). *Alternative:* a
  cache per account. Rejected: the same packages fetched once per seat.
- **D4. Online first, offline on timeout.** `deps.get` runs online with a
  30-second network timeout; on failure it runs once with `HEX_OFFLINE=1`.
  A lock row missing from the cache still fails, naming the package.

## Risks / Trade-offs

- [A stale cache hides a new release] -> offline is the fallback only;
  online runs first.
- [Cache corruption] -> the cache service verifies checksums through Hex
  on fetch; a bad entry is removed and fetched again.

## Migration Plan

Converge the role; the first cache fill runs at once. Rollback: unset
`HEX_HOME` in the account environment; Hex falls back to each account's
own cache.

## Open Questions

- `catch-dependency-drift-on-main-each-night` is not on main, so it is not
  in `depends_on`. Should this change wait for it? Recommended: yes for
  `coding-loop/FR-577`, which starts that command; `deployment/FR-432`
  stands alone and can land first. Add the dependency when the draft
  lands. Answered by SCR-001: yes. Task 1.1 waits for both
  `catch-dependency-drift-on-main-each-night` and
  `report-a-base-advisory-as-a-base-finding`; task 2.1
  (`deployment/FR-432`) stands alone and lands first.

## Reuse record

- Hex's own `HEX_HOME` cache and `HEX_OFFLINE`.
- The `loop_host` role's timer pattern (`slices.yml`, `steward.yml`).
- The drift command and its lanes (branch draft).

## Forward review

### Related changes

- `catch-dependency-drift-on-main-each-night` (branch only): the refresh
  this change triggers.
- `report-a-base-advisory-as-a-base-finding`: writes the event of D1.
- `hold-the-lock-through-fix` (branch only): lock writers for bumps.

### Options

Two-way door: an environment variable, a timer, an event reader.

### Load and time budget

The cache fill fetches only packages not yet cached; after the first fill,
seconds per run.

### Complexity

O(locked packages) per fill.

### Resource bounds

The cache holds the versions the tracked locks named; pruning is left to
a later change.

### Recursion and re-entry

The refresh lane landing triggers one fill; a fill triggers nothing.

### Failure and degraded mode

hex.pm down: the offline retry from the cache; a missing entry fails as
today, naming the package.

### Security and tenancy

The cache holds public packages only, checksummed by Hex. No credential;
private organisations are out of scope.

### Public interface

Role variables `lagrange_hex_cache_dir` and
`lagrange_hex_cache_schedule`; event `deps_offline_fallback`.

### Observability

Events for each fill, each offline fallback and each refresh trigger.

### Second and third step

A shared cache for npm assets in the same role.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:220`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.

### Measured

MEASURED 2026-11-24, by hand, on 130.17.17.61: EEF-CVE-2026-124283 for
`ash` (fixed only in 3.38.0; 3.37.7 is still affected) was published at
02:34 UTC. The first base finding in the prepush logs under `~/orch`
came at 03:56 UTC (`prepush-train9-1124.log`), and the bump lane
`lane/ashcve-lg-1124` started at 03:58 UTC: 1 h 24 min from publication
and 2 min from the first base finding to the lane's start, with no
timer. The bump changed one row of the root `mix.lock`; no other
tracked lock pins `ash`.
