## Why

Observed 2026-12-09 with the git primary on 178 and the CI mirror on 217.

- **The forward list is not the fleet's.** The primary's `post-receive` forwards to the dev1 mirror only (130.17.17.61, a host of another project, `standing-permissions` item 19), not to the 217 mirror. The hook's forward targets come from the row's own `forward:` and its check hosts (`lagrange@ffd5fccc88:packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:13`), so a fleet that names 217 as the next host still left 178 forwarding to dev1.
- **Claims land on a mirror that refuses them.** The 217 mirror held an armed forward target guard (`lagrange-forward-target`, `deployment/FR-2043`), which admits only a listed forwarder's push; `refs/claims/*` pushed by `ChangeClaim.take` (`lagrange@ffd5fccc88:packages/gatehouse_openspec/lib/gatehouse/open_spec/change_claim.ex:43`) was refused because the `id_remote`/`claims` remote of the lanes pointed at 217, not at the primary. Every lane's claim failed.

A hotfix may be in progress by hand; this change makes the fix durable through the `lagrange_host` roles.

## Evidence

- 2026-12-09, the primary on 178: its hook forwarded to dev1 only, not to 217. Template: `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:13`.
- 2026-12-09, the 217 mirror refused `refs/claims/*`; guard: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive:17`.

## What Changes

- **`deployment/FR-2302`: a mirror's forwards come from the fleet inventory.** The `post-receive` hook of each mirror forwards to exactly the hosts the fleet file names as that product's next holders, and to nothing else. A host the fleet does not list (a dev1 left from before) is never a target, and the converge prints the list per mirror and removes a forward it did not derive, aloud.
- **`deployment/FR-2303`: claims and id refs go to the primary.** `claims` and `ids` remotes of a lane or loop checkout are derived from the fleet's git primary, so `refs/claims/*` and `refs/ids/*` pushes land where no forward guard refuses them. A forward target's refusal of such a push names the primary's URL (`deployment/FR-2043`) and the lane's remote is repaired by the converge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2302` and `deployment/FR-2303` (added), beside `deployment/FR-2042` to `FR-2047` (the primary and its forward guard) and `deployment/FR-1529`.

## Non-Goals

- Starting the prepush on a forwarded push: `prove-main-on-each-move` (`deployment/FR-2221`).
- Switching the primary (`deployment/FR-2044`) or the guard's arming (`deployment/FR-2047`).
- Forwarding `refs/claims/*` between mirrors: claims live on the primary alone.

## Metric

- Lane branches or claims refused by a declared mirror: every lane on 2026-12-09; target 0.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Fleet` (derived forwards and claim remote), the `post-receive.j2` template, the loop role tasks.
- Tests: `packages/lagrange_host/test/loop_host_forward_list_test.exs` (new) and `packages/lagrange_host/test/host_fleet_primary_test.exs`.
