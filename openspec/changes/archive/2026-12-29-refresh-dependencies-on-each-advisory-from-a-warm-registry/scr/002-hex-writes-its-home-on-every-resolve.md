# SCR-002: Hex writes HEX_HOME on every resolve, and a scratch copy of mix.exs cannot resolve a checkout

Recommended: accept the replacement below; behaviour NO.

Status: accepted
Covers: openspec/changes/refresh-dependencies-on-each-advisory-from-a-warm-registry/design.md

## Trigger

Signature: design states what the implementation cannot do
Criterion: `deployment/FR-432`
Iterations affected: 1 (task 2.1, lane lgpins-1124, 2026-11-24)
Cost to date on this criterion: $0.00

## Current text

> - **D3. One cache per host.** `HEX_HOME` points at a directory shared by
>   the accounts of a host (group-readable, written only by the cache
>   service). The service runs `mix deps.get` in a scratch copy of each served
>   checkout's `mix.exs` and `mix.lock`, which fills the cache with the
>   locked versions.

and, under Resource bounds:

> The cache holds the versions of the tracked locks; the service prunes
> versions no lock has named for 30 days.

## Why the loop cannot satisfy it

1. Hex 2.7 (installed on the loop host) keeps its registry, `cache.bin`,
   and the package tarballs under `HEX_HOME`, and rewrites `cache.bin` on
   every `mix deps.get` that resolves (`~/.hex/cache.bin` of dev2 on
   130.17.17.61, rewritten at each fetch). A `HEX_HOME` only the service
   may write would make every loop account's `deps.get` fail to write it.
2. A served checkout's root `mix.exs` names path dependencies (Lagrange's
   `packages/*`); in a scratch copy of `mix.exs` and `mix.lock` alone they
   are missing, so the resolve fails before Hex fetches anything.
3. Pruning by age needs a record of when each lock last named a version,
   which no task builds; `deployment/FR-432` does not require it.

## Fault layer

Design

## Proposed replacement

> - **D3. One cache per host.** `HEX_HOME` points at a directory of the
>   loop group with mode 2775, created by a tmpfiles rule and owned by the
>   loop owner: the fill writes the packages, and every loop account writes
>   the registry Hex updates in it. The fill resolves, for each tracked
>   lock, a scratch project whose dependencies are exactly the lock's
>   hexpm entries at their locked versions, so the checkout's path
>   dependencies are not needed.

and under Resource bounds:

> The cache holds the versions the tracked locks named; pruning is left to
> a later change.

## Behavior change?

**NO**

`deployment/FR-432` and its scenarios are unchanged; this is how D3 is
built in task 2.1.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] tasks.md
- [x] design.md (D3 and Resource bounds above)

## Alternatives considered

- A cache per account with a shared read-only package store. Rejected:
  Hex has one home for both, and D3 already rejected a cache per account.
- `mix hex.package fetch` per lock row. Rejected: it writes a tarball to a
  directory, not into the cache `HEX_OFFLINE` reads.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; D3 and Resource bounds take the proposed replacement by the patch `lgasks-1203-refresh-dependencies-on-each-advisory-from-a-warm-registry.patch`. Reason: the written D3 would make every loop account's `deps.get` fail to write Hex's registry, and the replacement leaves `deployment/FR-432` unchanged.
