## Context

`Lagrange.Loop.Staging.deploy/5` runs one argv in a scratch worktree at H:
`mix host.deploy --host HOST --json`, or the product's `deploy:` argv
(`coding-loop/FR-309`). `lagrange-serve ROW DIR` (`deployment/FR-346`) is the
loop host's installer for a row's release; the loop owner may run it through
sudo. A product's release build is the only part that differs between
products.

## Decisions

D1. One new key, `staging: [release: [row:, dir:, build:, env:]]`, beside
`host:`, `smoke:` and `deploy:`. `row` and `dir` are required; `build` defaults
to `["mix", "release", "--overwrite"]`; `env` defaults to `[]` and is a list of
`{name, value}` string pairs. `release:` and `deploy:` are exclusive: two ways
to deploy would leave one silently unused.

D2. `Staging` runs two steps through the same `step/5` it already uses, named
`build` and `serve`, so a failure names its step in the hold item. `dir` is
joined to the scratch worktree path before the second step, so the installer
gets an absolute path the loop owner can read. `Config` rejects absolute and
`..` paths so a setting cannot point the installer outside the worktree.

D3. Failure: a non-zero build or serve exit is a failed deploy with no
rollback, as D8 of `serve-a-loop-rows-staging-from-the-loop-host` already says
for `deploy:`; `lagrange-serve` swaps back itself. Smoke commands run only
after the serve step succeeds, unchanged.

D4. Digest: the tag carries H. `lagrange-serve` prints no digest and a release
built from the scratch worktree at H is H by construction, so no output
parsing is needed. This also removes the wrapper's `digest` line.

D5. The sudo command is fixed to `/usr/local/sbin/lagrange-serve` (where the
`loop_host` role installs it); it is not a setting. A product that needs
another installer keeps `deploy:`.

D6. `MIX_ENV` and similar come from `env`, not from a shell prefix, so the
setting stays data and needs no `sh -c`.

## Risks

- The build runs as the loop owner in the scratch worktree and fetches deps; a
  cold build can be long. The existing step timeout of the staging deploy
  applies; no new timeout is added.
- The installer path is fixed; a host that moves it needs a change here.
