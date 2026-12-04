## Why

Advisories now warn and never block a release
(`report-dependency-advisories-without-blocking`), so nothing moves the locks
forward unless someone does it by hand, and the warnings pile up. The loop
host already proves main every night
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml:1`);
the same account can bump each lock within its ranges once a week, prove the
result with the full prepush and land it on green, so upgrades happen when
they are cheap and never hold a release. The loop host runs Linux.
The operator, 2026-11-24, choosing all three automation proposals: "All three. Take Linux into account too."

## Evidence

- 2026-11-24: an Axonn hotfix waited on a lock bump for an advisory; the
  operator asked that upgrades happen when it suits us.

## What Changes

- `lagrange-deps-refresh MIRROR PREPUSH_HELPER [REPO]` on the loop host
  clones the mirror's main, runs each lock's writer (the `deps_audit` writers
  of `.gatehouse.exs` and the defaults: `mix deps.update --all` for
  `mix.lock`, `npm update` for an npm lock), and commits the moved locks as
  one commit. It proves that commit with the prepush helper. On green it moves
  the mirror's main when main has not moved, else pushes
  `deps/refresh-YYYY-MM-DD`; on red it pushes that branch and names the red.
  Each run writes one verdict row and its outcome to
  `MIRROR/lagrange-deps-refresh`.
- The loop_host role writes a weekly `lagrange-deps-refresh` user service and
  timer per repository marked prepush, at `lagrange_loop_deps_refresh_schedule`.
- `deployment/FR-1498` says so.

## Non-Goals

- Moving a dependency past its range in `mix.exs` or `package.json`.
- Pushing to a remote other than the host's mirror.

## Decisions

- 2026-11-24, operator: approved with the two other automation changes of the
  day (`supersede-an-earlier-detached-remote-run`,
  `seed-a-new-worktree-from-the-main-checkout`). Recorded here as given.
- Nothing to update writes `unchanged` and runs no prepush.
