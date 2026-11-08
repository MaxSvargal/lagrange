## Why

`mix gatehouse.openspec.id_next --claim` pushes one blob per id to
`refs/ids/<id>` on the loop host's mirror. `.githooks/pre-push` runs
`mix openspec.check` for every push, so each claim waits a full
process check, and in a worktree whose change uses the ids being
claimed the check fails on those unreserved ids. No claim can land:
the mirror holds no `refs/ids`, and two claims hung on 2026-11-09.
The pushed blob carries no tree, so the check proves nothing about
it.

## What Changes

- `.githooks/pre-push` runs its checks only when a pushed remote ref
  is a branch or a tag (`refs/heads/*`, `refs/tags/*`). A push of
  only other refs, such as `refs/ids/*` and `refs/claims/*`, runs no
  check and exits 0 (`testing/FR-1112`, new scenario S4).

## Non-Goals

- A server-side check of claim refs.
- Any change to what a branch, tag or `main` push runs.

## Impact

- `.githooks/pre-push`, `ops/test/pre_push_claim_refs_test.exs`.
- Capability: `testing`.

## Consumers

- `IdClaims.claim/4` and every other push of a non-branch ref.
  Cost: none.
  Escape hatch: none needed; a branch or tag push is unchanged.
