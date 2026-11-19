## Context

`Ids.collisions/1` lists every id two changes declare. The step runs on
the whole tree at precommit, hand-back and landing. `UnreservedIds`
computes the ids the branch adds less the base's, looks each up in local
reservations and on the claim remote (`IdClaims`), blocks only an agent,
and skips the base branch (`Gatehouse.Base.skip/2`).

## Goals / Non-Goals

**Goals:** a collision fails the commit that makes it and no other; a
collision cannot be made on the base by hand.

**Non-Goals:** renumbering; moving claims.

## Decisions

- **D1. Scope by claimant.** A collision's claimants are the changes that
  declare the id. The step reads the diff against the base's merge base;
  if it touches a claimant's files the collision fails, else it is a base
  note. The landing mode (no diff) stays strict. *Alternative:* ignore
  collisions present on the base. Rejected: a lane that adds a third
  claimant would pass.
- **D2. The guard for everyone.** `UnreservedIds` drops the actor test and
  the base skip; it stays advisory only when the remote is absent or does
  not answer. A person's base commit with a hand-picked id is refused
  with the claim command.
- **D3. Base notes ride the existing channel.** The note is the same base
  finding the hand-back already prints for findings that fail on the base
  alone.

## Risks / Trade-offs

- [A person's urgent fix on main is refused for an unclaimed id] -> the
  fix is one command, `--claim ID`; the remote answers in seconds.
- [A lane renames a claimant's file] -> a rename touches it; the collision
  fails in that lane, which is where it can be fixed.

## Migration Plan

Existing collisions on the base become base notes in lanes and stay red
on landing until renumbered. Rollback: revert; the whole-tree mode
returns.

## Open Questions

- Which remotes hold claims when a repository has both GitHub `origin`
  and the dev server mirror? Options: (a) the remote `id_next` already
  pushes to, read from `.gatehouse.exs`; (b) both, a claim valid on
  either. Recommended: (a), one remote named in configuration, so a
  clone and the loop host read the same claims.

## Reuse record

- `Gatehouse.OpenSpec.Ids.collisions/1`, `IdClaims`, `IdReservations`.
- The hand-back's base-finding section.
- `Gatehouse.Base` for the merge base.

## Forward review

### Related changes

- Archived `reserve-requirement-ids-for-each-lane` and
  `claim-requirement-ids-on-the-shared-remote` built the claims this
  change reads; no open change is required.

### Options

Two-way door: a step mode and a guard scope.

### Load and time budget

One `git diff --name-only` against the merge base, already computed by
the gate; the claim lookup is what `UnreservedIds` does today.

### Complexity

O(collisions x claimant files).

### Resource bounds

None new.

### Recursion and re-entry

None.

### Failure and degraded mode

No diff available (detached or shallow): the step falls back to strict.

### Security and tenancy

n/a.

### Public interface

The step reports base notes; the guard applies to every actor.

### Observability

Base notes in the hand-back; the guard's findings in the verdict.

### Second and third step

A collision base note could open an item for the claimants' owners.

### Grounding

`ops/lib/gates.ex:295-302`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/unreserved_ids.ex:1-40`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex:109`.
