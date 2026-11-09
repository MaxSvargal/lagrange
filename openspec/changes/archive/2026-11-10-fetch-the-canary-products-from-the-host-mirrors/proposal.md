## Why

On the dev server every `mix prepush` prints `canary: skipped axonn fetch` and `Host key verification failed.` The canary clones Axonn from `git@github.com:GravitinoUp/axonn.io-elixir.git` in `ops/canary.exs`. The loop account has no GitHub known_hosts entry and holds no GitHub credentials (the owner's standing permissions list credentials as not handled by sessions), so the clone can never succeed there. Reelsberry, declared over https, would hit the same wall if it were private. The skip is correct under the user rule (an outage must not fail a push) and is not silent: the gate prints the yellow `canary: skipped ...` line with the git error and records the step as skipped. What is wrong is that the host always skips the products it exists to prove.

## What Changes

- `Ops.Canary.products/2` takes a mirror directory, default `LAGRANGE_CANARY_MIRRORS`. A product with a bare `<product>.git` there is fetched from that path instead of its declared address. Without the variable, or without the directory, nothing changes, so a developer machine still clones the declared address.
- The `loop_host` role writes `PREPUSH_MIRRORS` (the `lagrange_loop_mirror_root`) into the account's `prepush.env`, and `lagrange-prepush` sets `LAGRANGE_CANARY_MIRRORS` for the run. `lagrange-green` starts the same helper, so the green proof gets it too.

## Non-Goals

- Writing a known_hosts entry or a deploy key for GitHub on the host: it handles credentials, and the mirrors already hold the products' refs.
- Making a skipped canary fail the push, or louder than the existing yellow line and skipped step.
- Creating the `axonn` mirror: it is a `lagrange_loop_repos` row the host declaration owns, filled by a person's push (the role already warns about an empty mirror).

## Impact

- `ops/lib/canary.ex`, `ops/test/canary_test.exs`.
- `packages/lagrange_host`: `prepush.env.j2`, `lagrange-prepush`, `loop_host_prepush_test.exs`, CHANGELOG.
- Converge of the loop host applies it; until the `axonn` row exists and its mirror holds `main`, the canary still skips it.

## Consumers

- `mix lagrange.canary` and the `canary` prepush step on a loop host: fetch from the mirror when present. Escape hatch: unset `LAGRANGE_CANARY_MIRRORS`.
- Developer machines: none.
