## Context

`catch-dependency-drift-on-main-each-night` (approved, not on `main`)
defines `mix lagrange.loop deps_drift`: it takes each candidate of
`mix gatehouse.deps_drift`, opens `lane/deps-<package>-<version>` from the
base tip, applies the bump with the lock's writer (`testing/FR-938`), runs
the lane's precommit and prepush, pushes the lane, and opens an inbox item
keyed by package and version only when the lane is red (its design D3 and
D4). The loop host runs it nightly from `lagrange-deps-drift.timer` in a
seat's clone at the mirror's `main` (`deployment/FR-431`, design D5). The
lock writers live in `Gatehouse.DepsAudit` (`testing/FR-938`), on `main` in
`packages/gatehouse/lib/gatehouse/deps_audit.ex`.

## Goals / Non-Goals

**Goals:** every tracked lock moves within its requirements at least once a
week, through the same lane, gates and landing as any bump; a person hears
only of a red refresh.

**Non-Goals:** see the proposal.

## Decisions

- **D1. The refresh is a candidate kind of the nightly command.** On the
  configured weekday, `deps_drift` adds one `refresh` candidate per
  repository after the advisory and breaking-release candidates, so an
  advisory's own lane is opened first and the refresh carries the rest.
  *Alternative:* a second timer and command. Rejected: the same seat, clone,
  lane and inbox code would run twice; the nightly unit is already per
  repository.
- **D2. `mix deps.update --all` with each lock's writer.** It moves every
  locked package to the newest version its requirement allows, and never
  edits a requirement, so a refresh never carries a breaking release. A
  project whose writer `.gatehouse.exs` names is updated with that writer, as
  the drift's bump is.
- **D3. The ISO week is the idempotency key.** The lane is
  `lane/deps-refresh-<YYYY>-W<ww>`, and the inbox key
  `deps:refresh:<YYYY>-W<ww>`. A rerun in the same week finds the branch on
  the server and skips, as the drift draft's D3 does; the next week starts a
  new lane, and a red one from the week before stays for the landing or a
  person to drop.
- **D4. No change, no lane.** When no lock's bytes changed, the command
  records `deps_refresh` with `unchanged` and stops, so a quiet week costs
  one `deps.update` and no prepush.

## Risks / Trade-offs

- [A refresh that needs a code change stays red] -> the inbox item names
  the step; next week's refresh is a new lane, and the advisory lanes are
  not held by it.
- [One prepush a week per repository on the seat] -> it runs in the nightly
  unit, before the whole proof of `deployment/FR-295`, and only when a lock
  changed (D4).
- [The refresh and an advisory lane touch the same lock] -> the landing
  takes them one after another; the second is merged on the first, as any
  two lanes are.

## Migration Plan

Lands after `catch-dependency-drift-on-main-each-night`. No data change; the
first refresh runs on the first configured weekday after the host
converges. Rollback: set `deps: [refresh_weekday: nil]` or revert.

## Open Questions

None.

## Reuse record

- `mix lagrange.loop deps_drift`, its lane, gate, push and inbox steps
  (`coding-loop/FR-567`), and its nightly unit (`deployment/FR-431`).
- The lock writers of `testing/FR-938` in `Gatehouse.DepsAudit`.
- `Gatehouse.OpenSpec.LaneNew`, `LanePush`, `Lagrange.Loop.Inbox.open/2`,
  as the drift draft uses them.
- Considered and not used: Dependabot and Renovate, for the reasons the
  drift draft's reuse record gives (hosted services, credentials, they do
  not run the gates).

## Forward review

### Related changes

- `catch-dependency-drift-on-main-each-night`: required; this change adds a
  candidate kind to its command and lifts its "minor and patch" non-goal
  for one weekly lane.
- `refresh-dependencies-on-each-advisory-from-a-warm-registry`: its warm
  cache makes the weekly `deps.update` fetch from disk.

### Options

Two-way door: a config key and a candidate kind.

### Load and time budget

One `mix deps.update --all` per repository a week, plus one prepush when a
lock moved.

### Complexity

Constant per repository.

### Resource bounds

At most one refresh lane per repository and week.

### Recursion and re-entry

None.

### Failure and degraded mode

A failed `deps.update` (the registry down) records `deps_refresh` with
`failed` and its output, opens no lane, and the next week tries again.

### Security and tenancy

No new credential; the seat's clone and push are the drift command's.

### Public interface

`loop: [deps: [refresh_weekday:]]` in `.gatehouse.exs`; the `deps_refresh`
event.

### Observability

The `deps_refresh` event, with `unchanged`, `passed`, `failed` or `skipped`.

### Second and third step

A product that pins a dependency for a reason names it in a
`deps: [hold:]` list the refresh passes to `deps.update`; not built until a
product asks.

### Grounding

`openspec/changes/catch-dependency-drift-on-main-each-night/design.md` on lane `test-impact`
(D3 to D5), `packages/gatehouse/lib/gatehouse/deps_audit.ex`.
