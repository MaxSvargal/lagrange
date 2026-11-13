## Why

`serve-a-loop-rows-staging-from-the-loop-host` (not yet landed; this change lands after it) lets a product replace
`mix host.deploy` in the loop's staging deploy with its own command
(`coding-loop/FR-309`). A product that serves from the loop host still has to
write that command: RESHER's `scripts/staging-deploy.sh` builds a Phoenix
release and calls `lagrange-serve ROW DIR`, and every such product would write
the same three lines. The owner asked on 2026-11-14 that products avoid
wrappers and use the platform's own tool. The loop already knows the row, the
install command and the scratch worktree; only the build argv and the release
directory are the product's.

## What Changes

- `loop: [staging: [release: [row:, dir:, build:, env:]]]`. With it set, the
  staging deploy runs `build` (an argv, default `["mix", "release",
  "--overwrite"]`) with `env` in the scratch worktree at H, then
  `sudo -n /usr/local/sbin/lagrange-serve ROW DIR` with DIR resolved in that
  worktree, in place of `mix host.deploy`. Smoke, tag, ref, holds and the
  quiet window stay as `coding-loop/FR-045` and `coding-loop/FR-046` say.
- The tag's digest is H. A failed build or a failed install sets the hold
  `staging` and rolls nothing back, because `lagrange-serve` swaps back on a
  failed probe (`deployment/FR-346`).
- `Config` refuses `release:` together with `deploy:`, a missing `row:` or
  `dir:`, a `dir:` that is absolute or leaves the worktree, and a row that is
  not a plain account name.

## Non-Goals

- No change to `lagrange-serve`, to the `serve:` row, or to `deploy:`; `deploy:`
  stays for a product whose deploy is not a release install.
- No product-specific build steps in Lagrange: `build:` is the product's argv.

## Capabilities

### New Capabilities

- `coding-loop/FR-398` (the staging deploy builds and installs a release),
  `coding-loop/FR-399` (a failed build or install holds staging without a
  rollback), `coding-loop/FR-400` (the release setting refuses what cannot
  deploy).

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Config`, `Lagrange.Loop.Staging`,
moduledocs). A product with no `release:` sees no change.

## Consumers

- RESHER: `.gatehouse.exs` line 19 becomes `staging: [host: "dev-server",
  release: [row: "resher", dir: "_build/prod/rel/resher", env: [{"MIX_ENV",
  "prod"}], build: ["mix", "do", "deps.get", "--only", "prod", "+",
  "assets.deploy", "+", "release", "--overwrite"]], quiet_minutes: 10]` and
  `scripts/staging-deploy.sh` is deleted.
- Any product on a loop-host `serve:` row: the same setting.

Cost: one config key and three requirements.
Escape hatch: leave `release:` unset and keep `deploy:` or `mix host.deploy`.
