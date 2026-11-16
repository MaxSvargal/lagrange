## Why

MEASURED 2026-11-13 on the loop host `dev1@130.17.17.61`: the first RESHER `mix prepush` there passed its whole ExUnit suite (4028 of 4028) and then failed twice in the browser tier. First with "Could not find Playwright in ./assets", because `npm ci` had never run in the product clone's assets. Then with "Executable doesn't exist at /home/dev1/.cache/ms-playwright/chromium_headless_shell-1248/...", because no browser was installed. No `lagrange_host` role installs a Playwright browser (`grep ms-playwright` over `packages/lagrange_host/priv/ansible/roles` finds nothing). The orchestrator fixed it by hand with `npx playwright install chromium-headless-shell` in the product's assets as `dev1`, Playwright 1.64.1, browser `chromium_headless_shell-1248`; the binary runs with no missing shared library. Every host step goes through the platform's roles, so the hand step needs its role.

No open or archived change covers it: `clone-assets-into-lane-worktrees` (archived) clones `node_modules` into lane worktrees, not into the loop host's clones or the account's browser cache.

## What Changes

- A `lagrange_loop_repos` row MAY carry `assets`, the directory of the clone that holds the product's `package-lock.json` (RESHER: `assets`). This is the row shape the role already reads (`env`, `watch`, `prepush`, `serve`, `checkout`); no new surface.
- For a row with `assets`, the `loop_host` role runs, as each loop account, `npm ci` in that directory of the loop checkout and of every prepush seat clone, then `npx playwright install chromium chromium-headless-shell` from the same directory, so the browser is the one the product's lockfile pins. Both run only when the lock file (or, for the browser, the installed Playwright version) changed since the last good run, recorded in a stamp like the setup's.
- No root step. If the browser binary's shared libraries do not resolve, the converge names the missing libraries and does not install them.
- A failed step is named with the end of its output and leaves no stamp, like the setup (`deployment/FR-250` design D7); the converge goes on.
- The loop rows check refuses an `assets` that is not a relative path without `..`.

## Non-Goals

- Installing apt packages for the browser (`playwright install --with-deps`). Revisit if a binary's libraries stop resolving.
- Browsers other than `chromium` and `chromium-headless-shell`.
- Lane worktrees (`testing/FR-1184`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-358`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` (loop checkout), `tasks/prepush.yml` (seat clones), a new `tasks/browser.yml` they include
- `packages/lagrange_host/lib/lagrange_host/loop_rows.ex` (row check)
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`
- `packages/lagrange_host/test/loop_host_checkouts_test.exs`, `loop_host_prepush_test.exs`
- The RESHER row of the host declaration gains `assets: assets` (a host declaration edit, outside this repository's code).

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` (RESHER's `mix prepush` on `dev1` and `dev2`, and its loop checkout): the browser tier finds Playwright and its browser after a converge.
  Cost: one `npm ci` and one browser download per account on the first converge, then none until the lock moves.
  Escape hatch: a row without `assets` changes nothing.
- Axonn and Reelsberry rows: no `assets`, no change.
  Cost: none.
  Escape hatch: none needed.
