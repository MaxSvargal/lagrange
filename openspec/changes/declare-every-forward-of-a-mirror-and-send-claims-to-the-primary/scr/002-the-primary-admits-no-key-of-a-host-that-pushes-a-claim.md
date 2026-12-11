# SCR-002: the primary admits no key of a host that only pushes claims to it

Status: accepted

Recommended: add to `deployment/FR-478` `authorized` the `fleet_key` of each host holding a product whose chain the host heads, with the `git-shell` prefix, and to that host's `peers` and `known_hosts` the head, so a claim push of `deployment/FR-2303` reaches the primary over ssh with the fleet key.

## Trigger

Signature: gap
Criterion: deployment/FR-2303/S1, deployment/FR-478
Iterations affected: lane lghost-1211, task 2.1
Cost to date on this criterion: $0.00

## Current text

> `deployment/FR-478`: `authorized`: the `fleet_key` of each host that forwards to it or routes heavy runs to it, prefixed `restrict` on a check host and `restrict,command="git-shell -c \"$SSH_ORIGINAL_COMMAND\""` on a loop host; `peers`: the address and `host_key` of each host it forwards to or routes to;

> `deployment/FR-2303`: The `claims` and `ids` remotes of a checkout on a fleet host SHALL be the git primary's mirror of the product, whichever mirror the checkout's `origin` is. ... a claim take SHALL use the primary's remote.

## Why the loop cannot satisfy it

On lane `lghost-1211` the converge now points each checkout's `server` remote (the `id_remote` of `refs/claims/*` and `refs/ids/*`) at the primary's mirror, `<primary ssh>:/srv/git/<product>.git`. On the CI host (217) that url is reached over ssh as the primary's mirror owner. Under FR-478 the primary authorizes only the keys of hosts that forward to it or route to it; the CI host does neither, and the primary is not among the CI host's `peers`, so the fleet key is not offered and the primary's host key is not known. The hermetic S1 test proves the remote and the push to that url (rewritten to a local bare repository); a real claim from 217 fails at ssh unless the account carries its own access to the primary. Adding the key would change FR-478's `authorized` and `peers` lists, which FR-478/S1 asserts exactly (`dev.authorized == []`).

## Fault layer

Spec

## Proposed replacement

> `authorized`: the `fleet_key` of each host that forwards to it, routes heavy runs to it, or holds a product whose chain it heads (its claims and ids, `deployment/FR-2303`), prefixed as today; `peers`: the address and `host_key` of each host it forwards to or routes to, and the head of each product it holds when that head is another host.

## Behavior change?

**YES**

The primary admits, with the `git-shell` prefix, the fleet key of every host sharing a product with it; FR-478/S1's `dev.authorized` becomes the keys of `check` and `loop2`.

## Blast radius

coupled
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/deployment/spec.md (FR-478, MODIFIED in this change's delta)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for deployment/FR-478/S1 and deployment/FR-2303/S1 (an ssh-shaped check of `authorized` and `peers`)

## Alternatives considered

- Leave access to each loop account's own ssh key: no role writes or records such a key, so a fresh account fails its first claim silently. Rejected.
- Forward `refs/claims/*` from the target to the primary: a non-goal of this change ("claims live on the primary alone"). Rejected.

## Decision

By: orchestrator (grant 13)
Date: 2026-12-11
Rationale: claims from the CI host must reach the primary; a git-shell restricted fleet key is least privilege, and the alternatives fail silently or break the non-goal.
