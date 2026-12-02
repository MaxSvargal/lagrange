---
status: draft
---

## Why

On the loop host 217 `.gatehouse.exs` sets `staging: [host: "dev-server", release: [...]]`, so
`Lagrange.Loop.Staging.tick/4` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:45`) runs a
full prepush in a scratch worktree on every landing, builds the release, then fails at `sudo -n
/usr/local/sbin/lagrange-serve`, which that host does not have (it serves nothing; the loop_host role
installs the script only for rows with `serve:`). The failure sets the hold `staging`, which stood
for 2 days, and each landing burned a prepush and a build for nothing.

## What Changes

- **A release is skipped where nothing is served** (`coding-loop/FR-1987`): with `release:` set and
  no `lagrange-serve` on the machine, the staging tick is `:off` before the stability check, any
  prepush, build or hold.

## Capabilities

### Modified Capabilities

- `staging-deploy`: `coding-loop/FR-1987` (added).

## Impact

- lagrange_loop: `lib/lagrange/loop/staging.ex`, `test/lagrange/loop/staging_test.exs`.
