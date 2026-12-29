## Why

A product's `openspec/schemas` is usually an untracked link that
`gatehouse.openspec.schemas` makes to the schemas Lagrange ships. The
preflight extract holds only tracked files
(`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:142`), so every
Axonn change on `axonn-minimal` is refused before its first turn with
"unknown schema 'axonn-minimal'"; `move-dev-tooling-to-the-platform` was
refused three times in a row on 2026-11-30.

## What Changes

- When the extract has no `openspec/schemas`, the preflight links it to
  the shipped schemas of the `gatehouse_openspec` the product resolved.
- A tracked `openspec/schemas`, link or directory, is left as it is.

## Consumers

- Axonn: `openspec/changes/move-dev-tooling-to-the-platform/.openspec.yaml`
  and every other change on `axonn-minimal` start again.
- Reelsberry and any product set up with `gatehouse.openspec.schemas`:
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/schemas.ex` makes
  the same untracked link there.

Cost: one private function in the preflight.
Escape hatch: a product tracks its own `openspec/schemas`, which the extract keeps.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/preflight.ex` and its test.
