## Why

On 2026-11-22 the Axonn production deploy of 824263c40 (Lagrange pin
moved from 9233b445d to 039db116a) cut over and then exited 3 on
`fail drift 10 findings`. Eight of the ten were failures no converge
shows: `lagrange_gateway_root` undefined in `sandbox_confinement`'s
gateway tasks, and `lagrange_edge_site_files` empty in `platform`'s Caddy
site tasks. A `mix host.converge --check --tags confinement,platform`
from the Mac against the same host and pin, run minutes later, passed
every one of those tasks.

The drift service started at 22:32:43, while the deploy was still between
its two pushes. `deploy.sh --push` checks out the product commit in the
build tree first (the `.git/HEAD` change `<product>-drift.path` watches,
`deployment/FR-290`) and seeds `deps/lagrange` at the new pin only in its
second ssh session (`packages/lagrange_host/priv/bin/deploy.sh:160` and
`:146`). The check therefore ran the new product playbook over a mix of
old and new Lagrange roles: `86eb73711` had moved the gateway root default
from `sandbox_confinement` into `host_context`, and the check read the old
`host_context` with the new `sandbox_confinement`. Its summary names the
new tree (`deployment/FR-289`), so the status had no way to call it stale,
and the deploy failed on findings of a tree that never existed.

## What Changes

- **The check runs on a settled tree.** The drift run records the build
  tree's commit and the `deps/lagrange` commit before it starts and again
  when it ends. When either moved, or `deps/lagrange` is not at the
  revision `mix.lock` pins, it runs again, at most once more, and writes
  only the summary of a run whose tree held still.
- **A pin move starts the check too.** The path unit also watches
  `deps/lagrange/.git/HEAD`, so the second half of a push deploy is
  followed by a check of the tree it left.
- **The summary names the framework it read.** `lagrange` in the summary
  is the `deps/lagrange` commit the run read, beside the `mix.lock` pin,
  and `lagrange-status` reports `warn drift ... a check is pending` when
  the two differ.

## Capabilities

### Modified Capabilities

- `deployment`: a drift summary describes one settled tree; a pin move
  starts a check; a summary whose framework differs from the pin is
  pending, not failed.

## Impact

- `lagrange_host`: `roles/drift/files/product-drift-summarize`,
  `roles/drift/templates/lagrange-drift.path.j2`,
  `roles/platform/files/lagrange-status`; their tests.

## Non-Goals

- Running the check inside `mix host.deploy` (needs a sudo grant, the
  owner's call, as in `check-drift-against-the-tree-it-read`).

## Evidence

- `/var/lib/axonn/drift.json`, checked_at 2026-11-22T22:38:17Z, tree
  824263c40, lagrange 039db116a: changed 2, failed 8.
- `mix host.converge --check --host axonn-prod --tags confinement,platform`
  at 039db116a, 2026-11-22 ~22:55Z: the gateway and Caddy site tasks ok;
  one failure left, the live Caddy edge differing at
  `/apps/http/servers/srv0/errors`.

## Consumers

- Axonn: a production deploy through `packages/lagrange_host/priv/bin/deploy.sh`
  that moves the Lagrange pin stops exiting 3 on findings of a half-updated tree.
- Reelsberry: the same, read by `packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status`
  on the shared production host.

Cost: one summarizer change, one path line and a status branch, in `lagrange_host`.
Escape hatch: `systemctl start <product>-drift.service` runs a check by hand once the tree settles.
