## Context

`lagrange_gen.upgrade` already takes `from to` and is an Igniter task, the
upgrader shape Igniter composes. The product pin is a git ref, so the
versions are refs.

## Decisions

- **Refs as versions.** Upgraders receive the old and new refs and decide
  by `git merge-base --is-ancestor` whether their change lies between them.
- **Changelog from the tree, not from commit conventions.** Commits here are
  prose, not Conventional Commits, so `git_ops` cannot classify them. The
  CHANGELOG lines added between the refs are the curated record.
- **The renames ship upgraders.** `Lagrange.Effects` to `Lagrange.Outbox`,
  the old config keys and the package split are mechanical module and key
  renames, the case Igniter's `Igniter.Code.Module` handles.

## Reuse record

- `lagrange_gen.upgrade`, Igniter's upgrader composition, `git log`.

## Enforcement

Tests keyed `platform/FR-075/S1`, `S2` over a fixture product with two
refs of a fixture framework repo.

## Risks / Trade-offs

- **An upgrader that runs twice.** Mitigation: each upgrader is idempotent,
  as installers are under `platform/FR-074`.
